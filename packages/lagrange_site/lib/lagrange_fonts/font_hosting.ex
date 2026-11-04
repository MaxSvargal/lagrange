defmodule LagrangeFonts.FontHosting do
  @moduledoc """
  A reference's self-hosted typeface, fetched, read for its licence, and kept
  when the file says it may be.

  Runs once, inside the capture pass, over the page `Capture` returned: the
  `@font-face` rules in its linked sheets, each resolved against the address
  the sheet was served from, and in its inline `<style>` blocks, resolved
  against the page's base.

  A candidate is a requested family `LagrangeFonts.Fonts` would not
  take from the package catalog, for which the page declares at least one
  `@font-face`; a catalog family is never fetched, since a package needs no
  asset. One record per candidate goes to `Fonts.choose/2`'s `hosted:`:
  `%{requested, origin: :hosted, licence, faces: [...]}` when every kept face
  reads `OFL-1.1` or `Apache-2.0`, unrestricted, and stored; otherwise
  `%{requested, not_hosted: reason}`, `reason` one of `reasons/0`.

  Nothing here refuses the reference: any failure -- an unserved face, a
  file over budget, an absent or closed licence, a failed store -- becomes a
  reason on the family's record, and the family falls through to a
  substitute. Every face of a family is fetched and read before any is
  stored, and a store failure removes what was stored; a family whose bold
  is a different font is not the family, so one disqualifying face
  substitutes all of them.
  """
  @moduledoc tier: :public

  alias LagrangeFonts.FontSlug
  alias LagrangeSite.Fetch
  alias LagrangeFonts.FontFaces
  alias LagrangeFonts.FontLicence
  alias LagrangeFonts.Fonts

  # Bounds, checked against the fetched size before anything is stored; a
  # face past them is `oversize`, never truncated.
  @families 2
  @faces 4
  @face_bytes 1_048_576
  @reference_bytes 3 * 1_048_576

  @reasons ~w(licence_unstated licence_not_open licence_restricted unfetchable oversize malformed)

  # Formats a `format()` hint may name for a file `FontLicence` reads. A source
  # with no hint is tried too -- the bytes decide -- and anything else
  # (`embedded-opentype`, `svg`, `collection`) is passed over, as a browser
  # passes over a format it cannot render.
  @readable ["woff2", "woff", "truetype", "opentype", nil]

  @type face :: %{
          asset_id: String.t(),
          filename: String.t(),
          weight: String.t(),
          style: String.t(),
          format: String.t(),
          copyright: String.t() | nil
        }

  @type hosting ::
          %{requested: String.t(), origin: :hosted, licence: String.t(), faces: [face()]}
          | %{requested: String.t(), not_hosted: String.t()}

  @typedoc """
  How a kept face is stored and, if the family is abandoned part way, removed.
  The caller supplies it, because only it knows where the reference's
  faces belong.
  """
  @type store :: %{
          put: (String.t(), String.t(), binary() -> {:ok, map()} | {:error, term()}),
          discard: (map() -> term())
        }

  @doc "Hosted families per reference."
  @spec max_families() :: pos_integer()
  def max_families, do: @families

  @doc "Faces kept per family."
  @spec max_faces() :: pos_integer()
  def max_faces, do: @faces

  @doc "Bytes one face may be."
  @spec max_face_bytes() :: pos_integer()
  def max_face_bytes, do: @face_bytes

  @doc "Bytes every kept face of one reference may be together."
  @spec max_reference_bytes() :: pos_integer()
  def max_reference_bytes, do: @reference_bytes

  @doc "The closed \"not hosted\" vocabulary."
  @spec reasons() :: [String.t()]
  def reasons, do: @reasons

  @doc """
  The hosting record for each candidate family of one captured page.

  Options: `:store` (`t:store/0`; without it every candidate is
  `unfetchable`), `:catalog` as `Fonts.choose/2` takes it, and
  `:destination`, `:resolver` and `:transport` as `LagrangeSite.Fetch` takes them.
  """
  @spec host(map(), keyword()) :: [hosting()]
  def host(page, opts \\ []) do
    faces = declared_faces(page)

    page.styles
    |> Fonts.hosting_candidates(Keyword.take(opts, [:catalog]))
    |> Enum.map(fn family -> {family, Map.get(faces, FontSlug.key(family), [])} end)
    |> Enum.reject(fn {_family, declared} -> declared == [] end)
    |> Enum.take(@families)
    |> Enum.map_reduce(0, fn {family, declared}, used ->
      host_family(family, declared, used, opts)
    end)
    |> elem(0)
  end

  # ── faces the page declares ────────────────────────────────────────────

  defp declared_faces(page) do
    base = Map.get(page, :base) || page.source_url
    linked = Enum.zip(page.styles, Map.get(page, :style_sources, []))
    inline = page |> Map.get(:markup) |> inline_styles() |> Enum.map(&{&1, base})

    (linked ++ inline)
    |> Enum.flat_map(fn {css, served_from} -> FontFaces.read(css, served_from) end)
    |> Enum.group_by(&FontSlug.key(&1.family))
  end

  defp inline_styles(markup) when is_binary(markup) do
    markup
    |> LazyHTML.from_document()
    |> LazyHTML.query("style")
    |> Enum.map(&LazyHTML.text/1)
  end

  defp inline_styles(_markup), do: []

  # ── one family ─────────────────────────────────────────────────────────

  defp host_family(family, declared, used, opts) do
    with {:ok, fetched} <- fetch_all(kept(declared), opts),
         :ok <- within_budget(fetched, used),
         {:ok, licence} <- licensed(fetched),
         {:ok, faces} <- store_all(family, fetched, opts[:store]) do
      {%{requested: family, origin: :hosted, licence: licence, faces: faces},
       used + total_bytes(fetched)}
    else
      {:error, reason} -> {%{requested: family, not_hosted: reason}, used}
    end
  end

  # One face per weight and style, at most four, weights nearest the body
  # and bold weights first, upright before italic, then the page's order.
  defp kept(declared) do
    declared
    |> Enum.uniq_by(&{&1.weight, &1.style})
    |> Enum.with_index()
    |> Enum.sort_by(fn {face, index} ->
      {weight_distance(face.weight), face.style == "italic", index}
    end)
    |> Enum.take(@faces)
    |> Enum.map(fn {face, _index} -> face end)
  end

  defp weight_distance(weight) do
    case weight |> String.split() |> Enum.map(&Integer.parse/1) do
      [{only, ""}] -> nearest(only, only)
      [{low, ""}, {high, ""}] -> nearest(low, high)
      _unreadable -> 1_000
    end
  end

  # A variable range that spans 400 or 700 is as near as a face can be.
  defp nearest(low, high) do
    [400, 700]
    |> Enum.map(fn target ->
      if target in low..high//1, do: 0, else: min(abs(target - low), abs(target - high))
    end)
    |> Enum.min()
  end

  defp fetch_all(faces, opts) do
    Enum.reduce_while(faces, {:ok, []}, fn face, {:ok, fetched} ->
      case fetch(face, opts) do
        {:ok, bytes} -> {:cont, {:ok, [{face, bytes} | fetched]}}
        {:error, reason} -> {:halt, {:error, reason}}
      end
    end)
    |> case do
      {:ok, fetched} -> {:ok, Enum.reverse(fetched)}
      error -> error
    end
  end

  defp fetch(face, opts) do
    case Enum.find(face.sources, &(&1.format in @readable)) do
      nil ->
        {:error, "malformed"}

      source ->
        fetch_opts =
          opts
          |> Keyword.take([:destination, :resolver, :transport])
          |> Keyword.put(:max_bytes, @face_bytes)

        case Fetch.get(source.url, fetch_opts) do
          {:ok, %{status: status, body: bytes}} when status in 200..299 -> {:ok, bytes}
          {:error, %{kind: :response_too_large}} -> {:error, "oversize"}
          _unserved -> {:error, "unfetchable"}
        end
    end
  end

  defp within_budget(fetched, used) do
    if used + total_bytes(fetched) > @reference_bytes, do: {:error, "oversize"}, else: :ok
  end

  defp total_bytes(fetched),
    do: Enum.reduce(fetched, 0, fn {_face, bytes}, sum -> sum + byte_size(bytes) end)

  # Every face read, then the first that does not qualify names the reason.
  # Restricted is checked first: an `fsType` that forbids embedding forbids it
  # whatever the licence text says.
  defp licensed(fetched) do
    fetched
    |> Enum.map(fn {_face, bytes} -> FontLicence.read(bytes) end)
    |> Enum.reduce_while({:ok, nil}, fn
      {:error, :malformed}, _acc -> {:halt, {:error, "malformed"}}
      {:ok, %{restricted?: true}}, _acc -> {:halt, {:error, "licence_restricted"}}
      {:ok, %{licence: :unstated}}, _acc -> {:halt, {:error, "licence_unstated"}}
      {:ok, %{licence: :not_open}}, _acc -> {:halt, {:error, "licence_not_open"}}
      {:ok, %{licence: licence}}, {:ok, first} -> {:cont, {:ok, first || licence}}
    end)
  end

  # ── keeping the files ──────────────────────────────────────────────────

  defp store_all(_family, _fetched, nil), do: {:error, "unfetchable"}

  defp store_all(family, fetched, store) do
    fetched
    |> Enum.reduce_while({:ok, []}, fn {face, bytes}, {:ok, kept} ->
      {:ok, facts} = FontLicence.read(bytes)
      {extension, media_type} = container(facts.format, bytes)
      filename = filename(family, face, extension)

      case put(store, filename, media_type, bytes) do
        {:ok, asset} ->
          {:cont, {:ok, [{asset, record_face(asset, filename, face, extension, facts)} | kept]}}

        {:error, _reason} ->
          {:halt, {:abandoned, kept}}
      end
    end)
    |> case do
      {:ok, kept} ->
        {:ok, kept |> Enum.reverse() |> Enum.map(fn {_asset, face} -> face end)}

      {:abandoned, kept} ->
        Enum.each(kept, fn {asset, _face} -> discard(store, asset) end)
        {:error, "unfetchable"}
    end
  end

  # Rescued: nothing on this path should cost the reference, and a store is
  # the one step here that crosses into another domain, whose failures this
  # module does not get to enumerate.
  defp put(store, filename, media_type, bytes) do
    case store.put.(filename, media_type, bytes) do
      {:ok, asset} -> {:ok, asset}
      other -> {:error, other}
    end
  rescue
    error -> {:error, error}
  end

  defp discard(store, asset) do
    store.discard.(asset)
  rescue
    _error -> :ok
  end

  defp record_face(asset, filename, face, extension, facts) do
    %{
      asset_id: asset.id,
      filename: filename,
      weight: face.weight,
      style: face.style,
      format: extension,
      copyright: facts.copyright
    }
  end

  # The extension and media type come from the bytes `FontLicence` read,
  # not from the URL or the page's `format()` hint.
  defp container(:woff2, _bytes), do: {"woff2", "font/woff2"}
  defp container(:woff, _bytes), do: {"woff", "font/woff"}
  defp container(:sfnt, <<"OTTO", _rest::binary>>), do: {"otf", "font/otf"}
  defp container(:sfnt, _bytes), do: {"ttf", "font/ttf"}

  # `<family-slug>-<weight>-<style>.<ext>`; a variable range keeps both
  # ends, `100-900`.
  defp filename(family, face, extension) do
    "#{FontSlug.file(family)}-#{FontSlug.file(face.weight)}-#{face.style}.#{extension}"
  end
end
