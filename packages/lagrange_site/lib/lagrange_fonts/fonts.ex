defmodule LagrangeFonts.Fonts do
  @moduledoc """
  The typefaces a reference-derived design is set in: the reference's own
  family where it is openly licensed and can be used identically, else a
  close substitute from a named list.

  ## The substitute comes from a fixed list

  A fixed table makes the choice reviewable in one place and identical across
  runs, where "choose something close" answers differently each time.

  ## Licensing is a short, deliberate allowlist

  A licence cannot be read out of a stylesheet, so the question is "is this one
  of the faces established as openly licensed"; everything else is substituted.
  That trades a small fidelity cost for never shipping a licence nobody holds.

  ## A face the built application can host is preferred

  The built application has to ship the font, so the family handed back is
  preferably in `LagrangeFonts.FontCatalog`, embedded at compile time
  so it answers identically on every run, even with no network.

  The order is: the reference's family if open *and* hostable; else the
  table's substitute, if hostable; else the generic keyword's class default,
  if hostable. A requested family that fails the first test is recorded as
  `requested_obtainable: false` beside the choice.

  ## A family the reference hosts itself

  `hosted:` takes the records `LagrangeFonts.FontHosting` made at
  capture (or the choices read back off the row, same keys). A requested family
  with a hosted record resolves to it after the catalog, which stays first
  because a package installs every weight, and before the substitute. A hosted
  choice carries `licence`, `faces` and the `substitute` it displaced; a family
  recorded `not_hosted` keeps that reason beside the choice.

  When none is hostable the family is still chosen, first in a `stack` ahead of
  its generic class's open face: a typeface is never a reason to refuse, and
  `requested_obtainable: false` tells the build stage to decide. A stack with
  no generic keyword falls to the named fallback.

  ## What it reads

  `font-family` declarations in the captured stylesheets, most-declared first,
  via regex. A family named only in a media query or a preprocessor variable is
  missed, which yields the generic substitute: a dull failure, not a wrong one.
  """
  @moduledoc tier: :public

  # Openly licensed and used as-is. Every one of these ships under SIL OFL or
  # Apache 2.0 and is servable from a stylesheet without a licence being held.
  # Add to it from a licence, never from a recollection.
  @open ~w(
    inter roboto open-sans lato montserrat poppins nunito nunito-sans raleway
    work-sans dm-sans dm-serif-display space-grotesk manrope figtree outfit
    karla rubik public-sans source-sans-3 source-serif-4 ibm-plex-sans
    ibm-plex-serif ibm-plex-mono fira-sans playfair-display merriweather lora
    libre-baskerville eb-garamond bitter cormorant-garamond jost
    jetbrains-mono source-code-pro roboto-mono space-mono
  )

  # A proprietary or system face, and the open one chosen to stand in for it.
  # Closeness here means the metrics and the voice, not the outlines: a
  # substitute is a different typeface, and pretending otherwise is how a
  # layout that fit stops fitting.
  @substitutes %{
    "helvetica" => "Inter",
    "helvetica-neue" => "Inter",
    "arial" => "Inter",
    "sf-pro" => "Inter",
    "sf-pro-text" => "Inter",
    "sf-pro-display" => "Inter",
    "system-ui" => "Inter",
    "-apple-system" => "Inter",
    "segoe-ui" => "Inter",
    "sohne" => "Inter",
    "graphik" => "Public Sans",
    "circular" => "Manrope",
    "proxima-nova" => "Montserrat",
    "gotham" => "Montserrat",
    "futura" => "Jost",
    "avenir" => "Nunito Sans",
    "avenir-next" => "Nunito Sans",
    "gill-sans" => "Lato",
    "franklin-gothic" => "Work Sans",
    "georgia" => "Lora",
    "times" => "Source Serif 4",
    "times-new-roman" => "Source Serif 4",
    "garamond" => "EB Garamond",
    "baskerville" => "Libre Baskerville",
    "didot" => "Playfair Display",
    "bodoni" => "Playfair Display",
    "menlo" => "JetBrains Mono",
    "monaco" => "JetBrains Mono",
    "consolas" => "JetBrains Mono",
    "courier" => "Space Mono",
    "courier-new" => "Space Mono"
  }

  # Where a family is neither known-open nor in the substitute table, the
  # generic keyword in its own stack decides. A stack that ends `, serif` has
  # told us the one thing that matters.
  @by_class %{
    "serif" => "Source Serif 4",
    "sans-serif" => "Inter",
    "monospace" => "JetBrains Mono",
    "cursive" => "Playfair Display",
    "fantasy" => "Space Grotesk",
    "system-ui" => "Inter",
    "ui-sans-serif" => "Inter",
    "ui-serif" => "Source Serif 4",
    "ui-monospace" => "JetBrains Mono"
  }

  @generics Map.keys(@by_class)

  # What a document that declared nothing readable is set in. Named rather than
  # left to the caller, so "no fonts found" is still an answer.
  @fallback "Inter"

  # Three: a display face, a body face, and at most one more. A design that
  # declares eight families has a cascade, not eight typefaces, and carrying all
  # eight forward would hand the designer a list to guess from.
  @keep 3

  alias LagrangeFonts.FontSlug
  alias LagrangeFonts.FontCatalog

  @type origin :: :reference | :hosted | :substitute

  @type choice :: %{
          required(:requested) => String.t(),
          required(:family) => String.t(),
          required(:origin) => origin(),
          required(:requested_obtainable) => boolean(),
          optional(:licence) => String.t(),
          optional(:substitute) => String.t() | nil,
          optional(:faces) => [map()],
          optional(:not_hosted) => String.t(),
          optional(:stack) => [String.t()]
        }

  # The fields a hosted face keeps, named so a record read back with
  # string keys is atomised from this list and never from its own contents.
  # The resolution order. Class and fallback live inside `:substitute`.
  # `hosting_candidates/2` reads it too, so the capture fetches exactly the
  # families this order would host.
  @order [:catalog, :hosted, :substitute]

  @face_fields [:asset_id, :filename, :weight, :style, :format, :copyright]

  @doc """
  The families to set the design in, most-declared in the reference first.

  Takes the captured stylesheets -- a page capture's `styles` -- plus any further CSS text the caller has, such as the page's
  inline `<style>` blocks.

  Never empty: a reference whose stylesheets declared nothing readable
  yields the fallback.

  `:catalog` replaces the embedded `FontCatalog.families/0`, which is how a
  test reaches the unhostable family the generated catalog never produces.
  `:hosted` is the hosting records, string- or atom-keyed; see the moduledoc.
  """
  @spec choose([String.t()], keyword()) :: {:ok, [choice()]}
  def choose(stylesheets, opts \\ []) when is_list(stylesheets) do
    catalog = Keyword.get_lazy(opts, :catalog, &FontCatalog.families/0)
    hosted = opts |> Keyword.get(:hosted, []) |> by_requested()

    stylesheets
    |> ranked()
    |> Enum.map(fn {family, generic} -> resolve(family, generic, catalog, hosted) end)
    |> Enum.uniq_by(& &1.family)
    |> fallback()
  end

  @doc """
  The families the reference asks for, most-declared first, as `choose/2`
  ranks them -- at most three, none of them a generic keyword, and each once.

  Once: `ranked/1` keys on the family *and* its generic, so a sheet whose
  `@font-face` names a family (no generic) and whose `h1` uses it with
  `serif` would otherwise rank it twice, storing every hosted face twice.
  """
  @spec requested([String.t()]) :: [String.t()]
  def requested(stylesheets) when is_list(stylesheets) do
    stylesheets
    |> ranked()
    |> Enum.map(fn {family, _generic} -> family end)
    |> Enum.uniq_by(&(&1 |> String.trim() |> String.downcase()))
  end

  @doc """
  The requested families whose resolution would reach the hosted step -- the
  ones whose own files are worth fetching. Read off `@order`, the same list
  `choose/2` walks, so the capture never fetches a face the resolution would
  not use: a catalog family is never a candidate while the catalog comes first.
  Takes `:catalog` as `choose/2` does.
  """
  @spec hosting_candidates([String.t()], keyword()) :: [String.t()]
  def hosting_candidates(stylesheets, opts \\ []) when is_list(stylesheets) do
    catalog = Keyword.get_lazy(opts, :catalog, &FontCatalog.families/0)
    before = Enum.take_while(@order, &(&1 != :hosted))

    stylesheets
    |> requested()
    |> Enum.reject(fn family -> Enum.any?(before, &answers?(&1, family, catalog)) end)
  end

  # Whether a step ahead of `:hosted` settles the family without a record.
  defp answers?(:catalog, family, catalog),
    do: open?(family) and FontCatalog.hostable?(family, catalog)

  defp answers?(:substitute, _family, _catalog), do: true

  @doc """
  The face a design falls back to, exported so a test reads it rather than
  restating it.
  """
  @spec fallback_family() :: String.t()
  def fallback_family, do: @fallback

  @doc """
  Whether one family name is on the openly-licensed list.
  """
  @spec open?(String.t()) :: boolean()
  def open?(family) when is_binary(family), do: FontSlug.key(family) in @open

  defp ranked(stylesheets) do
    stylesheets
    |> Enum.flat_map(&stacks/1)
    |> Enum.flat_map(&primary/1)
    |> Enum.frequencies()
    |> Enum.sort_by(fn {{family, _generic}, count} -> {-count, family} end)
    |> Enum.take(@keep)
    |> Enum.map(fn {family_and_generic, _count} -> family_and_generic end)
  end

  # `font-family: <stack>;` and `font: ... <stack>;` are both declarations; only
  # the first is parsed. `font:` shorthand carries size and line-height in the
  # same value and is rare in the kind of stylesheet a modern reference ships.
  defp stacks(css) when is_binary(css) do
    ~r/font-family\s*:\s*([^;}]+)/i
    |> Regex.scan(css, capture: :all_but_first)
    |> Enum.map(fn [stack] -> stack end)
  end

  defp stacks(_other), do: []

  # The first family in a stack is the one the page wants; the rest are what it
  # settles for. The trailing generic keyword is kept alongside, because it is
  # what decides the substitute for a name nothing else knows.
  defp primary(stack) do
    families =
      stack
      |> String.split(",")
      |> Enum.map(
        &(&1
          |> String.trim()
          |> String.trim(~s("))
          |> String.trim("'")
          |> String.trim())
      )
      |> Enum.reject(&(&1 == ""))

    case Enum.reject(families, &(FontSlug.key(&1) in @generics)) do
      [] -> []
      [family | _rest] -> [{family, Enum.find(families, &(FontSlug.key(&1) in @generics))}]
    end
  end

  # The order: catalog, hosted, substitute, class, fallback.
  # Each step answers a choice, or `nil` to pass the family on. `:substitute`
  # always answers, so it is last and carries the class default and the
  # unhostable family's own stack with it.
  defp resolve(family, generic, catalog, hosted) do
    obtainable? = FontCatalog.hostable?(family, catalog)
    substituted = substitute(family, generic, catalog, obtainable?)
    record = Map.get(hosted, FontSlug.key(family))

    Enum.find_value(@order, fn
      :catalog -> from_catalog(family, obtainable?)
      :hosted -> from_record(record, family, obtainable?, substituted)
      :substitute -> with_reason(substituted, record)
    end)
  end

  defp from_catalog(family, obtainable?) do
    if open?(family) and obtainable? do
      %{
        requested: family,
        family: String.trim(family),
        origin: :reference,
        requested_obtainable: true
      }
    end
  end

  defp from_record(nil, _family, _obtainable?, _substituted), do: nil

  defp from_record(record, family, obtainable?, substituted) do
    case {field(record, :origin), field(record, :faces)} do
      {origin, [_ | _] = faces} when origin in [:hosted, "hosted"] ->
        %{
          requested: family,
          family: String.trim(family),
          origin: :hosted,
          requested_obtainable: obtainable?,
          licence: field(record, :licence),
          substitute: substitute_family(substituted),
          faces: Enum.map(faces, &face/1)
        }

      _not_hosted ->
        nil
    end
  end

  # A family that was tried and not hosted keeps the reason beside the choice
  # it fell through to.
  defp with_reason(choice, %{} = record) do
    case field(record, :not_hosted) do
      reason when is_binary(reason) -> Map.put(choice, :not_hosted, reason)
      _none -> choice
    end
  end

  defp with_reason(choice, _record), do: choice

  # An unhostable family's choice is the family itself; it names no substitute.
  defp substitute_family(%{stack: _stack}), do: nil
  defp substitute_family(%{family: family}), do: family

  defp face(record), do: Map.new(@face_fields, &{&1, field(record, &1)})

  # A record read back off the row has string keys; one handed over within the
  # capture pass has atoms. Both are read, by a named key.
  defp field(record, key) when is_map(record),
    do: Map.get(record, key, Map.get(record, Atom.to_string(key)))

  # First record per requested family wins; a record without one is not a
  # hosting record.
  defp by_requested(records) when is_list(records) do
    records
    |> Enum.filter(&is_map/1)
    |> Enum.reverse()
    |> Enum.flat_map(fn record ->
      case field(record, :requested) do
        requested when is_binary(requested) -> [{FontSlug.key(requested), record}]
        _absent -> []
      end
    end)
    |> Map.new()
  end

  defp by_requested(_records), do: %{}

  defp substitute(family, generic, catalog, obtainable?) do
    [Map.get(@substitutes, FontSlug.key(family)), by_class(generic)]
    |> Enum.reject(&is_nil/1)
    |> Enum.find(&FontCatalog.hostable?(&1, catalog))
    |> case do
      nil ->
        unhostable(family, generic)

      substitute ->
        %{
          requested: family,
          family: substitute,
          origin: :substitute,
          requested_obtainable: obtainable?
        }
    end
  end

  # Nothing hostable, and still no refusal. The family leads, its generic
  # class's open face follows, and the build decides how to host it --
  # `requested_obtainable: false` is how it knows to.
  defp unhostable(family, generic) do
    family = String.trim(family)

    %{
      requested: family,
      family: family,
      origin: :reference,
      requested_obtainable: false,
      stack: [family, by_class(generic), generic || "sans-serif"]
    }
  end

  defp by_class(nil), do: @fallback
  defp by_class(generic), do: Map.get(@by_class, FontSlug.key(generic), @fallback)

  defp fallback([]) do
    {:ok,
     [%{requested: @fallback, family: @fallback, origin: :substitute, requested_obtainable: true}]}
  end

  defp fallback(choices), do: {:ok, choices}
end
