defmodule Gatehouse.DocLinks do
  @moduledoc """
  every relative link and anchor in an agent-read doc resolves (`verification/FR-1081`)

  Also `verification/FR-1082` and `verification/FR-1083`. With `docs:
  [links:]` in `.gatehouse.exs`, a list of globs, every relative markdown
  link in a file the globs match, `[t](target)`, `![t](target)` and
  `[ref]: target`, names a path the repository lists (tracked, or untracked
  and not ignored) or a directory holding one, and its `#anchor` names a
  heading of the target by GitHub's slug. A target with a scheme, a link in
  a fenced block, an inline code span or an HTML comment, and an anchor into
  a file that is not markdown are skipped. Headings are the ATX kind
  (`## Title`); an explicit `<a id>` or `<a name>` also counts. With no
  `links:` the check reads nothing.
  """
  @moduledoc tier: :public

  @behaviour Gatehouse.Check

  alias Gatehouse.{Config, Finding, Glob, SourceRules}

  @rule "doc_links"
  @scheme ~r/\A(?:[a-zA-Z][a-zA-Z0-9+.\-]*:|\/\/)/
  @fence ~r/\A\s*(`{3,}|~{3,})/
  @closing ~r/\A\s*(`{3,}|~{3,})\s*\z/
  @code_span ~r/(`+).+?\1/u
  @inline ~r/\]\((<[^>]*>|(?:[^()\s]|\([^()\s]*\))*)(?:\s+(?:"[^"]*"|'[^']*'))?\s*\)/
  @definition ~r/\A\s{0,3}\[([^\]]+)\]:\s*(<[^>]*>|\S+)/
  @heading ~r/\A\s{0,3}\#{1,6}[ \t]+(.*?)(?:[ \t]+\#+)?[ \t]*\z/
  @explicit ~r/<a\s[^>]*?\b(?:id|name)\s*=\s*["']([^"']+)["']/i
  @markdown ~r/\.(?:md|markdown)\z/i

  @impl true
  def findings(root), do: findings(root, [])

  @doc """
  The findings over the docs the globs match. `globs:` is read when
  `docs: [links:]` is unset; `only:` narrows the docs read to those paths
  (relative to `root`), while every target still resolves against the whole
  listing.
  """
  @spec findings(Path.t(), globs: [String.t()], only: [String.t()]) :: [Finding.t()]
  def findings(root, opts) do
    globs = globs(root, Keyword.get(opts, :globs, []))
    only = Keyword.get(opts, :only, [])

    if globs == [] do
      []
    else
      listing = SourceRules.listed(root, "**", excluded: true)
      regex = Glob.to_regex(globs)
      docs = for rel <- listing, Regex.match?(regex, rel), only == [] or rel in only, do: rel
      scan(root, docs, MapSet.new(listing), directories(listing))
    end
  end

  @doc "The globs of the docs to read: `docs: [links:]` under `root`, else `default`."
  @spec globs(Path.t(), [String.t()]) :: [String.t()]
  def globs(root, default \\ []) do
    case :docs |> Config.section(root) |> Keyword.get(:links) do
      nil -> default
      links -> List.wrap(links)
    end
  end

  @doc """
  A gate step's outcome over `root`: `:ok`, or `{:error, text}` naming each
  finding. `argv` is the changed docs a scoped run reads, `[]` for every doc.
  """
  @spec run(Path.t(), [String.t()], globs: [String.t()]) :: :ok | {:error, String.t()}
  def run(root, argv, opts \\ []) do
    case findings(root, Keyword.put(opts, :only, argv)) do
      [] ->
        Mix.shell().info("doc_links: clean")

      found ->
        {:error, "doc_links:\n" <> Enum.map_join(found, "\n", &("  " <> Finding.describe(&1)))}
    end
  end

  # Every directory above a listed file, and the root as `""`.
  defp directories(listing) do
    dirs =
      listing
      |> Enum.map(&Path.dirname/1)
      |> Enum.uniq()
      |> Enum.flat_map(&ancestors/1)

    MapSet.new(["" | dirs])
  end

  defp ancestors("."), do: []

  defp ancestors(dir) do
    dir |> Path.split() |> Enum.scan(fn segment, parent -> Path.join(parent, segment) end)
  end

  defp scan(root, docs, files, dirs) do
    refs = for doc <- docs, ref <- refs(root, doc, files, dirs), do: ref

    slugs =
      for %{anchor: anchor, target: {:file, rel}} <- refs,
          anchor != "",
          Regex.match?(@markdown, rel),
          uniq: true,
          into: %{},
          do: {rel, heading_ids(root, rel)}

    Enum.flat_map(refs, &finding(&1, slugs))
  end

  defp refs(root, doc, files, dirs) do
    case File.read(Path.join(root, doc)) do
      {:ok, text} ->
        if String.valid?(text) do
          for {line, raw} <- links(text), ref <- [ref(doc, line, raw, files, dirs)], ref != nil do
            ref
          end
        else
          []
        end

      {:error, _} ->
        []
    end
  end

  defp ref(doc, line, raw, files, dirs) do
    unless Regex.match?(@scheme, raw) or raw == "" do
      {path, anchor} = split(raw)

      target =
        case resolve(doc, path) do
          :escape -> :missing
          "" when path == "" -> {:file, doc}
          rel -> classify(rel, files, dirs)
        end

      %{doc: doc, line: line, raw: raw, target: target, anchor: decode(anchor)}
    end
  end

  defp classify(rel, files, dirs) do
    cond do
      MapSet.member?(files, rel) -> {:file, rel}
      MapSet.member?(dirs, rel) -> :directory
      true -> :missing
    end
  end

  # `path` and `anchor` of a raw target: the query is dropped.
  defp split(raw) do
    {before, anchor} =
      case String.split(raw, "#", parts: 2) do
        [before, anchor] -> {before, anchor}
        [before] -> {before, ""}
      end

    {before |> String.split("?", parts: 2) |> hd() |> decode(), anchor}
  end

  defp decode(text) do
    URI.decode(text)
  rescue
    ArgumentError -> text
  end

  # The root-relative path `path` names from `doc`'s directory, `:escape`
  # when it leaves the root, `""` for the root itself.
  defp resolve(_doc, ""), do: ""

  defp resolve(doc, path) do
    segments =
      case path do
        "/" <> rooted -> Path.split(rooted)
        _ -> Path.split(Path.dirname(doc)) ++ Path.split(path)
      end

    segments
    |> Enum.reject(&(&1 in [".", "/"]))
    |> Enum.reduce_while([], fn
      "..", [] -> {:halt, :escape}
      "..", [_ | up] -> {:cont, up}
      segment, acc -> {:cont, [segment | acc]}
    end)
    |> case do
      :escape -> :escape
      reversed -> reversed |> Enum.reverse() |> Enum.join("/")
    end
  end

  defp finding(%{target: :missing} = ref, _slugs) do
    [
      report(
        ref,
        "link target `#{ref.raw}` is no file the repository lists; point it at the file that exists now, or drop the sentence"
      )
    ]
  end

  defp finding(%{target: {:file, rel}, anchor: anchor} = ref, slugs) when anchor != "" do
    case Map.fetch(slugs, rel) do
      {:ok, ids} ->
        if String.downcase(anchor) in ids,
          do: [],
          else: [
            report(
              ref,
              "link `#{ref.raw}` names no heading `##{anchor}` in `#{rel}`; use a heading that exists there, or drop the sentence"
            )
          ]

      :error ->
        []
    end
  end

  defp finding(_ref, _slugs), do: []

  defp report(ref, message),
    do: %Finding{rule: @rule, file: ref.doc, line: ref.line, message: message}

  @doc false
  # `{line, target}` of each relative-looking link in `text`, in order.
  @spec links(String.t()) :: [{pos_integer(), String.t()}]
  def links(text) do
    for {line, visible} <- visible(text),
        stripped = Regex.replace(@code_span, visible, ""),
        raw <- targets(stripped) do
      {line, raw}
    end
  end

  defp targets(line) do
    inline = for [_, target] <- Regex.scan(@inline, line), do: clean(target)

    case Regex.run(@definition, line) do
      [_, "^" <> _, _] -> inline
      [_, _, target] -> [clean(target) | inline]
      nil -> inline
    end
  end

  defp clean(target),
    do: target |> String.trim() |> String.trim_leading("<") |> String.trim_trailing(">")

  @doc false
  # `{line, text}` of each line outside a fenced block, with HTML comments blanked.
  @spec visible(String.t()) :: [{pos_integer(), String.t()}]
  def visible(text) do
    {kept, _state} =
      text
      |> String.split("\n")
      |> Enum.with_index(1)
      |> Enum.reduce({[], {nil, false}}, fn {line, n}, {kept, {fence, comment}} ->
        case fence do
          nil ->
            case Regex.run(@fence, line) do
              [_, marks] ->
                {kept, {String.first(marks) |> then(&{&1, String.length(marks)}), comment}}

              nil ->
                {clean, comment} = uncomment(line, comment)
                {[{n, clean} | kept], {nil, comment}}
            end

          {char, size} ->
            case Regex.run(@closing, line) do
              [_, marks] when binary_part(marks, 0, 1) == char and byte_size(marks) >= size ->
                {kept, {nil, comment}}

              _ ->
                {kept, {fence, comment}}
            end
        end
      end)

    Enum.reverse(kept)
  end

  # `line` without its HTML comment text, and whether a comment is still open.
  defp uncomment(line, true) do
    case String.split(line, "-->", parts: 2) do
      [_, rest] -> uncomment(rest, false)
      [_] -> {"", true}
    end
  end

  defp uncomment(line, false) do
    case String.split(line, "<!--", parts: 2) do
      [_] ->
        {line, false}

      [before, rest] ->
        {tail, open} = uncomment(rest, true)
        {before <> tail, open}
    end
  end

  # The anchors of the markdown file at `rel`, lower-case.
  defp heading_ids(root, rel) do
    case File.read(Path.join(root, rel)) do
      {:ok, text} -> ids(text)
      {:error, _} -> []
    end
  end

  @doc false
  @spec ids(String.t()) :: [String.t()]
  def ids(text) do
    {ids, _counts} =
      text
      |> visible()
      |> Enum.reduce({[], %{}}, fn {_n, line}, {ids, counts} ->
        explicit = for [_, id] <- Regex.scan(@explicit, line), do: String.downcase(id)

        case Regex.run(@heading, line) do
          [_, title] ->
            slug = slug(title)
            seen = Map.get(counts, slug, 0)
            id = if seen == 0, do: slug, else: "#{slug}-#{seen}"
            {[id | explicit] ++ ids, Map.put(counts, slug, seen + 1)}

          nil ->
            {explicit ++ ids, counts}
        end
      end)

    ids
  end

  @doc false
  # GitHub's anchor for a heading's text, before a repeat is numbered.
  @spec slug(String.t()) :: String.t()
  def slug(title) do
    title
    |> String.trim()
    |> then(&Regex.replace(~r/!?\[([^\]]*)\]\([^)]*\)/, &1, "\\1"))
    |> then(&Regex.replace(~r/<[^>]+>/, &1, ""))
    |> String.downcase()
    |> then(&Regex.replace(~r/[^\p{L}\p{N}\p{M}_\- ]/u, &1, ""))
    |> String.replace(" ", "-")
  end
end
