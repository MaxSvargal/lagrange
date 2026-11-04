defmodule Lagrange.Storage.Objects do
  use Boundary, top_level?: true, check: [in: false, out: false]

  @moduledoc """
  Where one asset's bytes live in the object store.

  `Lagrange.Storage.Filesystem` is this module's sibling and its model: that one
  derives a run's directory on this host, this one derives an asset's key in
  a bucket. The vocabulary is deliberately the same, because the failure
  being prevented is the same one.

  ## ⚠️ The key is derived, never supplied

  No function here takes a key. A caller hands over the tenant and the asset
  and gets back the one key they imply, so no writer can put one tenant's
  material under another's prefix.

  ## Refuses rather than repairs

  ⚠️ A segment that would escape its prefix is refused, not sanitised: a
  repaired key is a working write to the wrong place.

  ## The error names the field and never the value

  `{:unsafe_object_segment, :tenant_id}` carries no part of what failed, as
  `segment/2` in `Lagrange.Storage.Filesystem` does.

  ## `assets/` is an interposed literal

  A key is `<tenant_id>/assets/<asset_id>`, so a second kind of object in the
  bucket cannot collide with an asset.

  ## Configuration is absent by default and the refusal is the feature

  `config/config.exs` supplies no endpoint, bucket or credential — the same
  shape as the storage root. A default of
  the development stack's `127.0.0.1:9002` would let a node whose operator
  forgot the variable write tenant material to whatever answers on that port,
  succeeding on a laptop and failing — or worse, succeeding — on a server.
  """
  @moduledoc tier: :public

  # The whole-binary paths, `put/4` and `get/2`, hold the body in memory.
  @max_bytes 25_000_000
  @part_bytes 16 * 1024 * 1024
  @kinds [:asset, :artifact, :transcript, :run_archive]

  require Logger

  alias Lagrange.Storage.Objects.Presign

  @type kind :: :asset | :artifact | :transcript | :run_archive

  @type refusal ::
          {:object_store_not_configured, [atom()]}
          | {:object_too_large, pos_integer()}
          | {:object_store_refused, pos_integer()}
          | {:object_transport_failed, term()}
          | {:object_body_not_bytes, atom()}
          | :object_not_found
          | :range_not_satisfiable

  @doc """
  The configured object store, as a keyword list.

  Every key may be missing. `configuration/0` turns the absences into one named
  refusal rather than letting each caller discover them separately.
  """
  @spec config() :: keyword()
  def config do
    Lagrange.Config.moved_env(:lagrange_storage, __MODULE__, [])
  end

  @doc """
  The object key one asset's bytes live under: `<tenant_id>/assets/<asset_id>`.

  Takes the asset's own identity as a map, so the tenant cannot be omitted or
  substituted by a caller. An `Lagrange.Assets.Asset` struct satisfies it.

  Returns one of:

    * `{:ok, key}`
    * `{:error, {:unsafe_object_segment, :tenant_id | :asset_id}}`
    * `{:error, {:identity_incomplete, [atom()]}}`

  ⚠️ It does not touch the store. A key resolver with an effect could not be
  called to *ask* where an asset is — which the removal path does before it
  deletes anything.
  """
  @spec key(map()) ::
          {:ok, String.t()}
          | {:error, {:unsafe_object_segment, atom()} | {:identity_incomplete, [atom()]}}
  def key(%{tenant_id: tenant_id, id: asset_id}) do
    with {:ok, tenant} <- segment(tenant_id, :tenant_id),
         {:ok, asset} <- segment(asset_id, :asset_id) do
      {:ok, Enum.join([tenant, "assets", asset], "/")}
    end
  end

  def key(identity) when is_map(identity) do
    {:error, {:identity_incomplete, [:tenant_id, :id] -- Map.keys(identity)}}
  end

  @doc """
  Where a gallery template's picture lives:
  `platform/templates/<slug>/<digest>/<file>`.

  ⚠️ `platform/` is not a UUID, so it cannot be any tenant's prefix, and the
  segments get the same refusals a tenant key does. `file` is one of the two
  names the recorder writes; anything else is refused, so the picture route
  can pass a request's path segment here without first deciding it is safe.
  """
  @spec template_key(term(), term(), term()) ::
          {:ok, String.t()} | {:error, {:unsafe_object_segment, atom()}}
  def template_key(slug, digest, file) when file in ["preview.webp", "poster.webp"] do
    with {:ok, slug} <- segment(slug, :slug),
         {:ok, digest} <- segment(digest, :digest) do
      {:ok, Enum.join(["platform", "templates", slug, digest, file], "/")}
    end
  end

  def template_key(_slug, _digest, _file), do: {:error, {:unsafe_object_segment, :file}}

  @doc """
  Where a tool call's whole result lives (`agents/FR-433`):
  `<tenant_id>/transcripts/<run_id>/<tool_use_id>`.
  """
  @spec transcript_key(term(), term(), term()) ::
          {:ok, String.t()} | {:error, {:unsafe_object_segment, atom()}}
  def transcript_key(tenant_id, run_id, tool_use_id) do
    with {:ok, tenant} <- segment(tenant_id, :tenant_id),
         {:ok, run} <- segment(run_id, :run_id),
         {:ok, call} <- segment(tool_use_id, :tool_use_id) do
      {:ok, Enum.join([tenant, "transcripts", run, call], "/")}
    end
  end

  @doc """
  Where a compacted run's whole event stream lives (`agents/FR-431`):
  `<tenant_id>/transcripts/<run_id>/events.jsonl.gz`.
  """
  @spec run_archive_key(term(), term()) ::
          {:ok, String.t()} | {:error, {:unsafe_object_segment, atom()}}
  def run_archive_key(tenant_id, run_id) do
    with {:ok, tenant} <- segment(tenant_id, :tenant_id),
         {:ok, run} <- segment(run_id, :run_id) do
      {:ok, Enum.join([tenant, "transcripts", run, "events.jsonl.gz"], "/")}
    end
  end

  @doc """
  Where an `:object` artifact's bytes live (`engine/FR-402`):
  `<tenant_id>/artifacts/<id>`. Raises on an unsafe segment.
  """
  @spec artifact_key(%{tenant_id: term(), id: term()}) :: String.t()
  def artifact_key(%{tenant_id: tenant_id, id: id}) do
    with {:ok, tenant} <- segment(tenant_id, :tenant_id),
         {:ok, artifact} <- segment(id, :id) do
      Enum.join([tenant, "artifacts", artifact], "/")
    else
      {:error, reason} -> raise ArgumentError, "unsafe artifact key: #{inspect(reason)}"
    end
  end

  @doc """
  The prefix every one of a tenant's objects is under: `<tenant_id>/`.

  Exported so a test asserts confinement against the derivation rather than
  restating the layout as a literal.
  """
  @spec tenant_prefix(term()) ::
          {:ok, String.t()} | {:error, {:unsafe_object_segment, :tenant_id}}
  def tenant_prefix(tenant_id) do
    with {:ok, tenant} <- segment(tenant_id, :tenant_id) do
      {:ok, tenant <> "/"}
    end
  end

  @doc """
  Where one file of an organization's export lives (`tenancy/FR-031`):
  `exports/<tenant_id>/<export_id>/<name>`.

  ⚠️ Outside the tenant's prefix, so the purge's `delete_prefix/2` leaves an
  archive the owner has not downloaded yet; `delete_export/3` removes it.
  """
  @spec export_key(term(), term(), term()) ::
          {:ok, String.t()} | {:error, {:unsafe_object_segment, atom()}}
  def export_key(tenant_id, export_id, name) do
    with {:ok, tenant} <- segment(tenant_id, :tenant_id),
         {:ok, export} <- segment(export_id, :export_id),
         {:ok, name} <- segment(name, :name) do
      {:ok, Enum.join(["exports", tenant, export, name], "/")}
    end
  end

  @doc "Every key under one tenant's prefix; a store that is not configured holds none."
  @spec list_keys(term(), keyword()) ::
          {:ok, [String.t()]} | {:error, refusal() | {:unsafe_object_segment, :tenant_id}}
  def list_keys(tenant_id, opts \\ []) do
    with {:ok, prefix} <- tenant_prefix(tenant_id) do
      case configuration() do
        {:ok, _store} ->
          each_page(prefix, nil, opts, [], fn keys, acc -> {:ok, acc ++ keys} end)

        {:error, {:object_store_not_configured, _missing}} ->
          {:ok, []}
      end
    end
  end

  @doc "Removes every file of one export; an export already gone is `:ok`."
  @spec delete_export(term(), term(), keyword()) ::
          :ok | {:error, refusal() | {:unsafe_object_segment, atom()}}
  def delete_export(tenant_id, export_id, opts \\ []) do
    with {:ok, key} <- export_key(tenant_id, export_id, "x"),
         {:ok, _keys} <-
           each_page(String.trim_trailing(key, "x"), nil, opts, [], fn keys, acc ->
             with :ok <- delete_keys(keys, opts), do: {:ok, acc}
           end) do
      :ok
    end
  end

  @doc "A presigned GET of `key`, valid for at most 15 minutes."
  @spec presign_get(String.t(), keyword()) ::
          {:ok, String.t()} | {:error, {:object_store_not_configured, [atom()]}}
  def presign_get(key, opts \\ []) when is_binary(key) do
    with {:ok, store} <- configuration(), do: {:ok, Presign.url(store, :get, key, [], opts)}
  end

  @doc """
  The byte cap one object may not exceed, in bytes.

  Exported so a caller and a test assert against the module's number rather
  than restating it.
  """
  @spec max_bytes() :: pos_integer()
  def max_bytes, do: @max_bytes

  @doc "The size of each part but the last in a multipart write, in bytes."
  @spec part_bytes() :: pos_integer()
  def part_bytes, do: @part_bytes

  @doc """
  Writes bytes under a derived key.

  ⚠️ Takes a key produced by `key/1` rather than deriving one itself, because
  the write path needs the key twice — once to write and once to record on the
  asset — and deriving it in two places is two chances to derive it differently.
  `Lagrange.Assets` is the only caller and derives once.

  Returns `:ok`, or one of the refusals in `t:refusal/0`.

  ⚠️ A body over `max_bytes/0` is a **refusal, never a truncation**. A
  half-written object that the record then describes as whole is worse than
  no object at all — it looks like success, and every reader after it
  inherits the lie.
  """
  @spec put(String.t(), binary(), String.t(), keyword()) :: :ok | {:error, refusal()}
  def put(key, body, content_type, opts \\ [])
      when is_binary(key) and is_binary(body) and is_binary(content_type) do
    limit = Keyword.get(opts, :max_bytes, @max_bytes)

    if byte_size(body) > limit do
      {:error, {:object_too_large, limit}}
    else
      request(:put, key, opts,
        body: body,
        headers: [{"content-type", content_type}]
      )
      |> case do
        {:ok, %{status: status}} when status in 200..299 -> :ok
        other -> refuse(other, key)
      end
    end
  end

  @doc """
  Reads the bytes under a key.

  Returns `{:ok, %{body: binary(), content_type: String.t() | nil}}`, or a
  refusal. `{:error, :object_not_found}` is its own answer rather than an
  empty body: "the bytes are not there" must be distinguishable from "the
  bytes are zero-length", and a record can legitimately describe an empty
  file.
  """
  @spec get(String.t(), keyword()) ::
          {:ok, %{body: binary(), content_type: String.t() | nil}} | {:error, refusal()}
  def get(key, opts \\ []) when is_binary(key) do
    limit = Keyword.get(opts, :max_bytes, @max_bytes)

    case request(:get, key, opts, []) do
      {:ok, %{status: status, body: body} = response} when status in 200..299 ->
        cond do
          not is_binary(body) ->
            {:error, {:object_body_not_bytes, type_of(body)}}

          byte_size(body) > limit ->
            {:error, {:object_too_large, limit}}

          true ->
            {:ok, %{body: body, content_type: header(response, "content-type")}}
        end

      other ->
        refuse(other, key)
    end
  end

  @doc """
  The size ceiling for one kind of object, in bytes (`assets/FR-015`), from
  `config :lagrange_storage, Lagrange.Storage.Objects, ceilings: [kind: bytes]`. A kind with
  none configured keeps `max_bytes/0`.
  """
  @spec ceiling(kind()) :: pos_integer()
  def ceiling(kind) when kind in @kinds do
    config() |> Keyword.get(:ceilings, []) |> Keyword.get(kind, @max_bytes)
  end

  @doc "`:ok` when `size` bytes fit under `kind`'s ceiling, else the refusal naming it."
  @spec admit(kind(), non_neg_integer()) :: :ok | {:error, {:object_too_large, pos_integer()}}
  def admit(kind, size) when is_integer(size) and size >= 0 do
    case ceiling(kind) do
      limit when size > limit -> {:error, {:object_too_large, limit}}
      _limit -> :ok
    end
  end

  @doc """
  Writes an enumerable of binaries under a key without holding it whole
  (`assets/FR-015`): one PUT when it fits in a part, otherwise a multipart
  upload in `:part_size` parts (16 MiB by default). At most two parts are held
  at once.

  Options: `:kind` (default `:asset`) or `:max_bytes` for the ceiling, `:size`
  to refuse a declared size before any request, `:part_size`, `:transport`.
  A source over the ceiling aborts the upload and is refused.
  """
  @spec put_stream(String.t(), Enumerable.t(), String.t(), keyword()) ::
          :ok | {:error, refusal()}
  def put_stream(key, source, content_type, opts \\ [])
      when is_binary(key) and is_binary(content_type) do
    limit = Keyword.get(opts, :max_bytes) || ceiling(Keyword.get(opts, :kind, :asset))
    part_size = Keyword.get(opts, :part_size, @part_bytes)

    with :ok <- declared_fits(Keyword.get(opts, :size), limit),
         {:ok, _store} <- configuration() do
      source
      |> parts(part_size)
      |> Enum.reduce_while(%{pending: nil, upload: nil, sent: 0, number: 0}, fn part, state ->
        sent = state.sent + byte_size(part)

        cond do
          sent > limit -> {:halt, {:too_large, state, limit}}
          state.pending == nil -> {:cont, %{state | pending: part, sent: sent}}
          true -> advance(key, content_type, part, %{state | sent: sent}, opts)
        end
      end)
      |> finish(key, content_type, opts)
    end
  end

  defp declared_fits(nil, _limit), do: :ok
  defp declared_fits(size, limit) when size > limit, do: {:error, {:object_too_large, limit}}
  defp declared_fits(_size, _limit), do: :ok

  defp advance(key, content_type, part, state, opts) do
    :erlang.garbage_collect()

    with {:ok, upload} <- ensure_upload(state.upload, key, content_type, opts),
         number = state.number + 1,
         {:ok, etag} <- upload_part(key, upload.id, number, state.pending, opts) do
      {:cont,
       %{
         state
         | pending: part,
           number: number,
           upload: %{upload | parts: [{number, etag} | upload.parts]}
       }}
    else
      {:error, reason} -> {:halt, {:failed, state, reason}}
    end
  end

  defp ensure_upload(nil, key, content_type, opts) do
    with {:ok, id} <- create_multipart(key, content_type, opts), do: {:ok, %{id: id, parts: []}}
  end

  defp ensure_upload(upload, _key, _content_type, _opts), do: {:ok, upload}

  defp finish({:too_large, state, limit}, key, _content_type, opts) do
    abandon(state.upload, key, opts)
    {:error, {:object_too_large, limit}}
  end

  defp finish({:failed, state, reason}, key, _content_type, opts) do
    abandon(state.upload, key, opts)
    {:error, reason}
  end

  defp finish(%{upload: nil, pending: pending}, key, content_type, opts) do
    request(:put, key, opts, body: pending || "", headers: [{"content-type", content_type}])
    |> case do
      {:ok, %{status: status}} when status in 200..299 -> :ok
      other -> refuse(other, key)
    end
  end

  defp finish(%{upload: upload, pending: pending, number: number} = state, key, _type, opts) do
    with {:ok, etag} <- upload_part(key, upload.id, number + 1, pending, opts),
         :ok <-
           complete_multipart(
             key,
             upload.id,
             Enum.reverse([{number + 1, etag} | upload.parts]),
             opts
           ) do
      :ok
    else
      {:error, reason} ->
        abandon(state.upload, key, opts)
        {:error, reason}
    end
  end

  defp abandon(nil, _key, _opts), do: :ok
  defp abandon(%{id: id}, key, opts), do: abort_multipart(key, id, opts)

  defp parts(source, size) do
    Stream.transform(
      source,
      fn -> {[], 0} end,
      fn chunk, {buffer, held} ->
        cut([buffer, chunk], held + IO.iodata_length(chunk), size, [])
      end,
      fn
        {_buffer, 0} = acc -> {[], acc}
        {buffer, held} -> {[IO.iodata_to_binary(buffer)], {[], held}}
      end,
      fn _acc -> :ok end
    )
  end

  defp cut(buffer, held, size, out) when held >= size do
    <<part::binary-size(^size), rest::binary>> = IO.iodata_to_binary(buffer)
    cut([:binary.copy(rest)], held - size, size, [part | out])
  end

  defp cut(buffer, held, _size, out), do: {Enum.reverse(out), {buffer, held}}

  @doc """
  Starts a multipart upload under `key` and returns its upload id.
  """
  @spec create_multipart(String.t(), String.t(), keyword()) ::
          {:ok, String.t()} | {:error, refusal()}
  def create_multipart(key, content_type, opts \\ []) do
    case request(:post, key, opts,
           params: [{"uploads", ""}],
           headers: [{"content-type", content_type}]
         ) do
      {:ok, %{status: 200, body: body}} when is_binary(body) ->
        case xml_values(body, "UploadId") do
          [id | _] -> {:ok, id}
          [] -> {:error, {:object_store_refused, 200}}
        end

      other ->
        refuse(other, key)
    end
  end

  @doc "Uploads one part of a multipart upload and returns its ETag."
  @spec upload_part(String.t(), String.t(), pos_integer(), binary(), keyword()) ::
          {:ok, String.t()} | {:error, refusal()}
  def upload_part(key, upload_id, number, bytes, opts \\ []) do
    case request(:put, key, opts,
           params: [{"partNumber", Integer.to_string(number)}, {"uploadId", upload_id}],
           body: bytes
         ) do
      {:ok, %{status: status} = response} when status in 200..299 ->
        {:ok, header(response, "etag")}

      other ->
        refuse(other, key)
    end
  end

  @doc """
  The parts the store holds for a multipart upload, as
  `[%{number: n, etag: etag, size: bytes}]` in part order.
  """
  @spec list_parts(String.t(), String.t(), keyword()) ::
          {:ok, [%{number: pos_integer(), etag: String.t(), size: non_neg_integer()}]}
          | {:error, refusal()}
  def list_parts(key, upload_id, opts \\ []), do: list_parts(key, upload_id, nil, [], opts)

  defp list_parts(key, upload_id, marker, found, opts) do
    params =
      [{"uploadId", upload_id}] ++
        if(marker, do: [{"part-number-marker", marker}], else: [])

    case request(:get, key, opts, params: params) do
      {:ok, %{status: 200, body: body}} when is_binary(body) ->
        found = found ++ listed_parts(body)

        case {xml_values(body, "IsTruncated"), xml_values(body, "NextPartNumberMarker")} do
          {["true" | _], [next | _]} -> list_parts(key, upload_id, next, found, opts)
          _ -> {:ok, Enum.sort_by(found, & &1.number)}
        end

      other ->
        refuse(other, key)
    end
  end

  defp listed_parts(body) do
    ~r{<Part>(.*?)</Part>}s
    |> Regex.scan(body, capture: :all_but_first)
    |> Enum.map(fn [part] ->
      %{
        number: part |> xml_values("PartNumber") |> hd() |> String.to_integer(),
        etag: part |> xml_values("ETag") |> hd(),
        size: part |> xml_values("Size") |> hd() |> String.to_integer()
      }
    end)
  end

  @doc "Completes a multipart upload from `[{number, etag}]` in part order."
  @spec complete_multipart(String.t(), String.t(), [{pos_integer(), String.t()}], keyword()) ::
          :ok | {:error, refusal()}
  def complete_multipart(key, upload_id, parts, opts \\ []) do
    body =
      "<CompleteMultipartUpload>" <>
        Enum.map_join(parts, fn {number, etag} ->
          "<Part><PartNumber>#{number}</PartNumber><ETag>#{xml_escape(etag)}</ETag></Part>"
        end) <> "</CompleteMultipartUpload>"

    case request(:post, key, opts,
           params: [{"uploadId", upload_id}],
           body: body,
           headers: [{"content-type", "application/xml"}]
         ) do
      {:ok, %{status: 200, body: response}} ->
        if is_binary(response) and String.contains?(response, "<Error>"),
          do: {:error, {:object_store_refused, 200}},
          else: :ok

      other ->
        refuse(other, key)
    end
  end

  @doc "Abandons a multipart upload; one already gone is `:ok`."
  @spec abort_multipart(String.t(), String.t(), keyword()) :: :ok | {:error, refusal()}
  def abort_multipart(key, upload_id, opts \\ []) do
    case request(:delete, key, opts, params: [{"uploadId", upload_id}]) do
      {:ok, %{status: status}} when status in 200..299 or status == 404 -> :ok
      other -> refuse(other, key)
    end
  end

  @doc """
  The object's size and stored content type, without its bytes.
  """
  @spec head(String.t(), keyword()) ::
          {:ok,
           %{byte_size: non_neg_integer(), content_type: String.t() | nil, etag: String.t() | nil}}
          | {:error, refusal()}
  def head(key, opts \\ []) when is_binary(key) do
    case request(:head, key, opts, []) do
      {:ok, %{status: status} = response} when status in 200..299 ->
        {:ok,
         %{
           byte_size: response |> header("content-length") |> to_integer(),
           content_type: header(response, "content-type"),
           etag: header(response, "etag")
         }}

      other ->
        refuse(other, key)
    end
  end

  @doc """
  Reads the bytes `first..last` (inclusive) of an object. A range past the
  end is answered with what exists; one starting past it is
  `{:error, :range_not_satisfiable}`.
  """
  @spec get_range(String.t(), Range.t(), keyword()) ::
          {:ok, %{body: binary(), content_type: String.t() | nil}} | {:error, refusal()}
  def get_range(key, first..last//1 = range, opts \\ [])
      when is_binary(key) and first >= 0 and last >= first do
    limit = Keyword.get(opts, :max_bytes, @max_bytes)

    if Range.size(range) > limit do
      {:error, {:object_too_large, limit}}
    else
      case request(:get, key, opts, headers: [{"range", "bytes=#{first}-#{last}"}]) do
        {:ok, %{status: status, body: body} = response} when status in 200..299 ->
          if is_binary(body),
            do:
              {:ok,
               %{
                 body: binary_part(body, 0, min(byte_size(body), Range.size(range))),
                 content_type: header(response, "content-type")
               }},
            else: {:error, {:object_body_not_bytes, type_of(body)}}

        {:ok, %{status: 416}} ->
          {:error, :range_not_satisfiable}

        other ->
          refuse(other, key)
      end
    end
  end

  @doc """
  Streams an object, or the `:range` (`first..last`) of it, into a
  collectable: a file stream, a hashing collector, or a chunked
  `Plug.Conn`. Returns the collectable's result. Bytes reach the collectable
  only from a success response.
  """
  @spec stream_to(String.t(), Collectable.t(), keyword()) :: {:ok, term()} | {:error, refusal()}
  def stream_to(key, collectable, opts \\ []) when is_binary(key) do
    headers =
      case Keyword.get(opts, :range) do
        nil -> []
        first..last//1 -> [{"range", "bytes=#{first}-#{last}"}]
      end

    case request(:get, key, opts, headers: headers, into: collectable) do
      {:ok, %{status: status, body: collected}} when status in 200..299 -> {:ok, collected}
      {:ok, %{status: 416}} -> {:error, :range_not_satisfiable}
      other -> refuse(other, key)
    end
  end

  @doc "The size and SHA-256 of a stored object, read by streaming it."
  @spec digest(String.t(), keyword()) ::
          {:ok, %{byte_size: non_neg_integer(), checksum: String.t()}} | {:error, refusal()}
  def digest(key, opts \\ []), do: stream_to(key, Lagrange.Storage.Objects.Digest.new(), opts)

  @doc """
  Presigned `UploadPart` URLs for one reserved key and upload id, valid for
  15 minutes (`assets/FR-016`). Each URL signs the key, the upload id and its
  part number, so it writes that part of that key and nothing else.

  Options: `:now` (the signing time), `:expires` (seconds, at most 900).
  """
  @spec presign_parts(String.t(), String.t(), [pos_integer()], keyword()) ::
          {:ok, [%{part: pos_integer(), url: String.t()}]}
          | {:error, {:object_store_not_configured, [atom()]}}
  def presign_parts(key, upload_id, numbers, opts \\ []) do
    with {:ok, store} <- configuration() do
      {:ok,
       Enum.map(numbers, fn number ->
         query = [{"partNumber", Integer.to_string(number)}, {"uploadId", upload_id}]
         %{part: number, url: Presign.url(store, :put, key, query, opts)}
       end)}
    end
  end

  defp xml_values(body, tag) do
    ~r{<#{tag}>(.*?)</#{tag}>}s
    |> Regex.scan(body, capture: :all_but_first)
    |> Enum.map(fn [value] -> xml_unescape(value) end)
  end

  defp xml_unescape(value) do
    value
    |> String.replace("&quot;", "\"")
    |> String.replace("&#34;", "\"")
    |> String.replace("&lt;", "<")
    |> String.replace("&gt;", ">")
    |> String.replace("&amp;", "&")
  end

  defp to_integer(nil), do: 0
  defp to_integer(value) when is_integer(value), do: value
  defp to_integer(value) when is_binary(value), do: String.to_integer(value)

  @doc """
  Removes the bytes under a key.

  ⚠️ A key that is already absent is `:ok`, not a refusal. The removal must
  be able to run twice — the record is deleted last, so a retry after a
  crash between the two halves re-issues this call — and a delete that
  failed on absence would make the second attempt permanently impossible.
  """
  @spec delete(String.t(), keyword()) :: :ok | {:error, refusal()}
  def delete(key, opts \\ []) when is_binary(key) do
    case request(:delete, key, opts, []) do
      {:ok, %{status: status}} when status in 200..299 or status == 404 -> :ok
      other -> refuse(other, key)
    end
  end

  @doc """
  Removes every object under one tenant's prefix (`tenancy/FR-015`).

  Lists with `ListObjectsV2` and deletes each page with one `DeleteObjects`.
  An empty prefix is `:ok`, and so is a store that is not configured: nothing
  can have been stored in it.
  """
  @spec delete_prefix(term(), keyword()) ::
          :ok | {:error, refusal() | {:unsafe_object_segment, :tenant_id}}
  def delete_prefix(tenant_id, opts \\ []) do
    with {:ok, prefix} <- tenant_prefix(tenant_id) do
      case configuration() do
        {:ok, _store} ->
          delete_pages(prefix, nil, opts)

        {:error, {:object_store_not_configured, missing}} ->
          Logger.info("object store not configured; no objects to remove",
            missing: missing
          )

          :ok
      end
    end
  end

  defp delete_pages(prefix, token, opts) do
    with {:ok, _} <-
           each_page(prefix, token, opts, [], fn keys, acc ->
             with :ok <- delete_keys(keys, opts), do: {:ok, acc}
           end),
         do: :ok
  end

  defp each_page(prefix, token, opts, acc, fun) do
    params =
      [{"list-type", "2"}, {"prefix", prefix}] ++
        if(token, do: [{"continuation-token", token}], else: [])

    with {:ok, %{status: 200, body: %{"ListBucketResult" => listing}}} <-
           request(:get, "", opts, params: params, decode_body: true),
         keys = listing |> Map.get("Contents", []) |> List.wrap() |> Enum.map(& &1["Key"]),
         {:ok, acc} <- fun.(keys, acc) do
      case listing do
        %{"IsTruncated" => "true", "NextContinuationToken" => next} ->
          each_page(prefix, next, opts, acc, fun)

        _ ->
          {:ok, acc}
      end
    else
      {:ok, %{status: 200}} -> {:error, {:object_store_refused, 200}}
      other -> refuse(other, prefix)
    end
  end

  defp delete_keys([], _opts), do: :ok

  defp delete_keys(keys, opts) do
    body =
      ~s|<Delete><Quiet>true</Quiet>| <>
        Enum.map_join(keys, &"<Object><Key>#{xml_escape(&1)}</Key></Object>") <>
        "</Delete>"

    md5 = :crypto.hash(:md5, body) |> Base.encode64()

    case request(:post, "", opts,
           params: [{"delete", ""}],
           body: body,
           headers: [{"content-type", "application/xml"}, {"content-md5", md5}]
         ) do
      {:ok, %{status: 200, body: response}} ->
        if is_binary(response) and String.contains?(response, "<Error>"),
          do: {:error, {:object_store_refused, 200}},
          else: :ok

      other ->
        refuse(other, "")
    end
  end

  defp xml_escape(value) do
    value
    |> String.replace("&", "&amp;")
    |> String.replace("<", "&lt;")
    |> String.replace(">", "&gt;")
  end

  # ⚠️ The refusal carries the status, never the key or the body: both embed a
  # tenant id.
  defp refuse({:ok, %{status: 404}}, _key), do: {:error, :object_not_found}
  defp refuse({:ok, %{status: status}}, _key), do: {:error, {:object_store_refused, status}}
  defp refuse({:error, {:object_store_not_configured, _} = reason}, _key), do: {:error, reason}
  defp refuse({:error, reason}, _key), do: {:error, {:object_transport_failed, reason}}

  defp request(method, key, opts, extra) do
    with {:ok, store} <- configuration() do
      transport = Keyword.get(opts, :transport, &default_transport/1)

      transport.(%{
        method: method,
        key: key,
        store: store,
        body: Keyword.get(extra, :body),
        headers: Keyword.get(extra, :headers, []),
        params: Keyword.get(extra, :params, []),
        decode_body: Keyword.get(extra, :decode_body, false),
        receive_timeout: Keyword.get(opts, :receive_timeout),
        into: Keyword.get(extra, :into)
      })
    end
  end

  @doc """
  The configured store as a map, or a refusal naming the keys that are absent.

  ⚠️ The refusal names the **keys** and never their values, for the reason
  `segment/2` gives — and here the values are credentials, so the rule that is
  a discipline elsewhere is the whole point here.
  """
  @spec configuration() :: {:ok, map()} | {:error, {:object_store_not_configured, [atom()]}}
  def configuration do
    store = config()

    required = [:endpoint, :bucket, :region, :access_key_id, :secret_access_key]

    case Enum.reject(required, fn key -> present?(Keyword.get(store, key)) end) do
      [] ->
        {:ok, Map.new(required, fn key -> {key, Keyword.fetch!(store, key)} end)}

      missing ->
        {:error, {:object_store_not_configured, missing}}
    end
  end

  defp present?(value) when is_binary(value), do: String.trim(value) != ""
  defp present?(_), do: false

  # ⚠️ Endpoint and credentials are passed as options: otherwise
  # `ReqS3.handle_s3_url/1` reads stray `AWS_*` variables and signs for a real
  # account nobody chose.
  #
  # `redirect: false`, so the configuration and not a `3xx` picks the
  # destination; `decode_body: false`, so stored JSON comes back as bytes.
  defp default_transport(
         %{method: method, key: key, store: store, body: body, headers: headers} = request
       ) do
    into = request[:into]

    # ⚠️ `:aws_endpoint_url_s3` goes to `ReqS3.attach/2`, never `Req.new/1`,
    # which raises on it. Only real Garage catches this; injected-transport
    # tests do not.
    Req.new(
      url: "s3://#{store.bucket}/#{key}",
      method: method,
      body: body,
      headers: headers,
      params: request[:params] || [],
      redirect: false,
      decode_body: request[:decode_body] || false,
      receive_timeout: request[:receive_timeout] || 15_000,
      retry: retry(method, body, request[:receive_timeout] || into),
      aws_sigv4: [
        service: :s3,
        region: store.region,
        access_key_id: store.access_key_id,
        secret_access_key: store.secret_access_key
      ]
    )
    |> ReqS3.attach(aws_endpoint_url_s3: store.endpoint)
    |> Req.merge(if(into, do: [into: collect_into(into), raw: true], else: []))
    |> Req.request()
    |> case do
      {:ok, response} ->
        {:ok,
         %{status: response.status, headers: response.headers, body: collected(response, into)}}

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp retry(_method, _body, custom) when not is_nil(custom), do: false

  defp retry(method, body, nil)
       when method in [:put, :delete] and (is_binary(body) or is_list(body) or is_nil(body)),
       do: :transient

  defp retry(_method, _body, nil), do: :safe_transient

  defp collect_into(collectable) do
    fn {:data, data}, {req, resp} ->
      if resp.status in 200..299 do
        {acc, fun} = Req.Response.get_private(resp, :collector) || Collectable.into(collectable)

        {:cont,
         {req, Req.Response.put_private(resp, :collector, {fun.(acc, {:cont, data}), fun})}}
      else
        {:cont, {req, %{resp | body: resp.body <> data}}}
      end
    end
  end

  defp collected(response, nil), do: response.body

  defp collected(%{status: status} = response, collectable) when status in 200..299 do
    {acc, fun} = Req.Response.get_private(response, :collector) || Collectable.into(collectable)
    fun.(acc, :done)
  end

  defp collected(response, _collectable) do
    case Req.Response.get_private(response, :collector) do
      {acc, fun} -> fun.(acc, :halt)
      nil -> :ok
    end

    response.body
  end

  defp header(%{headers: headers}, name) when is_map(headers) do
    headers |> Map.get(name, []) |> List.wrap() |> List.first()
  end

  defp header(%{headers: headers}, name) when is_list(headers) do
    Enum.find_value(headers, fn {key, value} ->
      if String.downcase(to_string(key)) == name, do: value |> List.wrap() |> List.first()
    end)
  end

  defp header(_response, _name), do: nil

  defp type_of(value) when is_map(value), do: :map
  defp type_of(value) when is_list(value), do: :list
  defp type_of(value) when is_nil(value), do: nil
  defp type_of(_value), do: :other

  # ⚠️ Checked as bytes, not as a path: a store keeps `a/../b` literally and a
  # later consumer resolves it. Separator, traversal and empty segment refused.
  #
  # ⚠️ `%2F` and `%2E%2E` are refused too. The key travels in a URL path on the
  # way to the store, so a segment carrying its own escaping decides where it
  # lands after this check has already approved it.
  defp segment(value, field) when is_binary(value) do
    cond do
      value == "" ->
        {:error, {:unsafe_object_segment, field}}

      value in [".", ".."] ->
        {:error, {:unsafe_object_segment, field}}

      String.contains?(value, ["/", "\\", <<0>>]) ->
        {:error, {:unsafe_object_segment, field}}

      String.contains?(String.downcase(value), ["%2f", "%5c", "%2e"]) ->
        {:error, {:unsafe_object_segment, field}}

      String.starts_with?(value, ".") ->
        {:error, {:unsafe_object_segment, field}}

      true ->
        {:ok, value}
    end
  end

  defp segment(_value, field), do: {:error, {:unsafe_object_segment, field}}
end
