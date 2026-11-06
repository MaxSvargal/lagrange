defmodule Gatehouse.OpenSpec.Evidence do
  @moduledoc """
  A dated incident paragraph in a living spec leaves for one `Evidence:`
  line linking the archived delta that holds its text
  (`verification/FR-1071`).

  A paragraph moves when it is requirement-body prose (not a scenario, a
  fence or an `ash-derived` region), carries a dated `MEASURED`, `REPORTED`
  or `OBSERVED` marker, a warning sign or the backticked name of an
  archived change, states no obligation, and its text appears, whitespace
  aside, in an archived delta. The delta of the same capability is
  preferred, else the earliest. A dated paragraph with no archived copy
  stays and is reported. An `Evidence:` line whose link does not resolve,
  or that has none, is reported.
  """
  @moduledoc tier: :public

  @behaviour Gatehouse.Check

  alias Gatehouse.Finding
  alias Gatehouse.OpenSpec.Tree

  @dated ~r/\b(MEASURED|REPORTED|OBSERVED)( on| by)? \d{4}-\d{2}-\d{2}/
  @warning "⚠️"
  @backticked ~r/`([a-z0-9][a-z0-9-]*)`/
  @normative ~r/\b(MUST|SHALL|SHOULD|REQUIRED)\b/
  @pointer_prefix "Evidence: "
  @pointer_link ~r/\[([^\]]+)\]\(([^)]+)\)/

  @type index :: [{String.t(), String.t(), String.t()}]
  @type stats :: %{
          moved: [pos_integer()],
          unanchored: [pos_integer()],
          pointers: [{pos_integer(), [String.t()]}]
        }

  @impl true
  def findings(root) do
    tree = Tree.load(root)
    index = index(tree)

    for {capability, path, body} <- tree.specs,
        {_text, stats} = rewrite(body, capability, index, tree.dir),
        finding <- findings(root, path, stats),
        do: finding
  end

  defp findings(root, path, stats) do
    moved =
      for line <- stats.moved,
          do: %Finding{
            rule: "evidence",
            file: path,
            line: line,
            message:
              "an archived delta holds this incident paragraph: `mix gatehouse.openspec.evidence` replaces it with an Evidence: line"
          }

    unanchored =
      for line <- stats.unanchored,
          do: %Finding{
            rule: "evidence",
            file: path,
            line: line,
            message:
              "dated history no archived delta holds: move it into the change that made it history, or drop its date and change name if the spec keeps it as rationale"
          }

    base = Path.join(root, Path.dirname(path))

    unresolved =
      for {line, hrefs} <- stats.pointers,
          hrefs == [] or not Enum.all?(hrefs, &resolves?(&1, base)),
          do: %Finding{
            rule: "evidence",
            file: path,
            line: line,
            message: "an Evidence: line with no link, or a link that does not resolve"
          }

    moved ++ unanchored ++ unresolved
  end

  defp resolves?(href, base),
    do: href =~ ~r{\A[a-z][a-z0-9+.-]*:}i or File.exists?(Path.expand(href, base))

  @doc "Rewrites each living spec under `root` whose rewrite is pending; returns the paths written."
  @spec write(Path.t()) :: [String.t()]
  def write(root) do
    tree = Tree.load(root)
    index = index(tree)

    for {capability, path, body} <- tree.specs,
        {text, _} = rewrite(body, capability, index, tree.dir),
        text != body do
      File.write!(Path.join(root, path), text)
      path
    end
  end

  defp index(tree),
    do:
      Enum.map(tree.archived_deltas, fn {change, path, body} ->
        {change, path, normalize(body)}
      end)

  # One spec's text against `index` (`[{change, delta_path, normalized_text}]`,
  # oldest first): the text and the lines of the moved and unanchored
  # paragraphs and of each `Evidence:` line with its links. Running it on its
  # own output changes nothing.
  @doc false
  @spec rewrite(String.t(), String.t(), index(), String.t()) :: {String.t(), stats()}
  def rewrite(text, capability, index, dir \\ "openspec") do
    {paragraphs, separators} = split(text)
    lines = lines(paragraphs, separators)
    changes = changes(index)

    {kept, acc} =
      paragraphs
      |> Enum.zip(contexts(paragraphs))
      |> Enum.with_index()
      |> Enum.map_reduce(%{moved: [], unanchored: [], links: %{}, pointers: []}, fn
        {{para, {:body, req}}, i}, acc ->
          classify(para, req, i, {capability, index, changes, dir}, acc)

        {{para, _}, i}, acc ->
          {{i, para}, acc}
      end)

    stats = %{
      moved: acc.moved |> Enum.reverse() |> Enum.map(&lines[&1]),
      unanchored: acc.unanchored |> Enum.reverse() |> Enum.map(&lines[&1]),
      pointers:
        acc.pointers
        |> Enum.reverse()
        |> Enum.map(fn {i, hrefs} -> {lines[i], hrefs} end)
    }

    {join(place_pointers(kept, acc.links), separators), stats}
  end

  defp classify(para, req, i, {capability, index, changes, dir}, acc) do
    cond do
      String.starts_with?(para, @pointer_prefix) ->
        links =
          Regex.scan(@pointer_link, para) |> Enum.map(fn [_, name, href] -> {name, href} end)

        {{i, {:pointer, req}},
         add_links(
           %{acc | pointers: [{i, Enum.map(links, &elem(&1, 1))} | acc.pointers]},
           req,
           i,
           links
         )}

      evidence?(para, changes) ->
        case anchor(para, capability, index, dir) do
          nil ->
            {{i, para},
             if(dated?(para, changes),
               do: %{acc | unanchored: [i | acc.unanchored]},
               else: acc
             )}

          link ->
            {{i, {:moved, req}}, add_links(%{acc | moved: [i | acc.moved]}, req, i, [link])}
        end

      true ->
        {{i, para}, acc}
    end
  end

  defp evidence?(para, changes),
    do:
      (dated?(para, changes) or String.contains?(para, @warning)) and
        not Regex.match?(@normative, para)

  defp dated?(para, changes) do
    Regex.match?(@dated, para) or
      Enum.any?(Regex.scan(@backticked, para), fn [_, name] -> MapSet.member?(changes, name) end)
  end

  defp changes(index) do
    for {change, _, _} <- index,
        name <- [change, String.replace(change, ~r/\A\d{4}-\d{2}-\d{2}-/, "")],
        into: MapSet.new(),
        do: name
  end

  # The line each paragraph starts on, by index.
  defp lines(paragraphs, {separators, _}) do
    {starts, _} =
      paragraphs
      |> Enum.zip(separators)
      |> Enum.map_reduce(1, fn {para, sep}, at ->
        start = at + newlines(sep)
        {start, start + newlines(para)}
      end)

    starts |> Enum.with_index(fn start, i -> {i, start} end) |> Map.new()
  end

  defp newlines(text), do: text |> String.graphemes() |> Enum.count(&(&1 == "\n"))

  defp add_links(acc, req, i, links) do
    links =
      Map.update(acc.links, req, {i, links}, fn {first, existing} ->
        {min(first, i), Enum.uniq(existing ++ links)}
      end)

    %{acc | links: links}
  end

  # One pointer per requirement, at its first moved or existing pointer
  # paragraph; every other moved paragraph is dropped with its separator.
  defp place_pointers(kept, links) do
    Enum.map(kept, fn
      {i, {kind, req}} when kind in [:pointer, :moved] ->
        case links[req] do
          {^i, links} -> pointer_line(links)
          _ -> :drop
        end

      {_i, para} ->
        para
    end)
  end

  defp pointer_line(links),
    do:
      @pointer_prefix <>
        Enum.map_join(links, ", ", fn {name, href} -> "[#{name}](#{href})" end) <> "."

  defp anchor(para, capability, index, dir) do
    needle = normalize(para)
    candidates = Enum.filter(index, fn {_, _, text} -> String.contains?(text, needle) end)

    preferred =
      Enum.find(candidates, fn {_, path, _} ->
        path |> Path.dirname() |> Path.basename() == capability
      end) ||
        List.first(candidates)

    case preferred do
      nil -> nil
      {change, path, _} -> {change, "../../" <> Path.relative_to(path, dir)}
    end
  end

  defp normalize(text), do: text |> String.split() |> Enum.join(" ")

  # Each paragraph is paired with the separator before it, and trailing
  # whitespace is held aside, so a dropped paragraph takes its gap with it.
  defp split(text) do
    body = String.trim_trailing(text)
    trail = binary_part(text, byte_size(body), byte_size(text) - byte_size(body))
    parts = Regex.split(~r/\n{2,}/, body, include_captures: true)
    {Enum.take_every(parts, 2), {["" | parts |> Enum.drop(1) |> Enum.take_every(2)], trail}}
  end

  defp join(paragraphs, {separators, trail}) do
    paragraphs
    |> Enum.zip(separators)
    |> Enum.reject(fn {para, _} -> para == :drop end)
    |> Enum.map_join(fn {para, sep} -> sep <> para end)
    |> Kernel.<>(trail)
  end

  # `{:body, requirement_heading}` for prose in a requirement's body, `:other`
  # otherwise. Fences and derived regions span blank lines, so the state
  # carries across paragraphs.
  defp contexts(paragraphs) do
    {contexts, _} =
      Enum.map_reduce(
        paragraphs,
        %{req: nil, scenario: false, fence: false, derived: false},
        &context/2
      )

    contexts
  end

  defp context(para, st) do
    first = para |> String.split("\n", parts: 2) |> hd()
    st = heading(first, st)

    after_para = %{
      st
      | fence: toggles_fence(para, st.fence),
        derived: toggles_derived(para, st.derived)
    }

    inside? = st.fence or after_para.fence or st.derived or after_para.derived

    body? =
      not inside? and not String.starts_with?(first, "#") and st.req != nil and not st.scenario

    {if(body?, do: {:body, st.req}, else: :other), after_para}
  end

  defp heading("### Requirement:" <> _ = first, st), do: %{st | req: first, scenario: false}
  defp heading("#### " <> _, st), do: %{st | scenario: true}

  defp heading(first, st),
    do: if(Regex.match?(~r/^\#{1,3} /, first), do: %{st | req: nil, scenario: false}, else: st)

  defp toggles_fence(para, open) do
    fences =
      para
      |> String.split("\n")
      |> Enum.count(&String.starts_with?(String.trim_leading(&1), "```"))

    if rem(fences, 2) == 1, do: not open, else: open
  end

  defp toggles_derived(para, open) do
    cond do
      String.contains?(para, "ash-derived:end") -> false
      String.contains?(para, "ash-derived:start") -> true
      true -> open
    end
  end
end
