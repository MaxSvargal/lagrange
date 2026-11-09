defmodule Gatehouse.OpenSpec.Hygiene do
  @moduledoc """
  Every living requirement has an id and every scenario an anchor
  (`verification/FR-1072`). A requirement heading with no id takes the next
  free one of its spec's namespace from `Gatehouse.OpenSpec.IdNext`; a
  scenario heading with no `{#...}` anchor takes the next `S<n>` after the
  highest its requirement holds. An existing id or anchor never changes.
  A requirement whose body states more than five normative sentences, as
  `Gatehouse.OpenSpec.ObligationLock` counts them, is reported as advisory.
  """
  @moduledoc tier: :public

  @behaviour Gatehouse.Check

  alias Gatehouse.Finding
  alias Gatehouse.OpenSpec.Tree

  @requirement ~r/^### Requirement:\s+(?<title>.*)$/
  @id ~r/`(?<id>[a-z][a-z0-9-]*\/FR-[0-9a-z]+)`/
  @heading_ns ~r/^### Requirement:.*?`(?<ns>[a-z][a-z0-9-]*)\/FR-[0-9]/m
  @anchor ~r/\{#[^}\s]+\}/
  @scenario_n ~r/\{#[^}\s]+\/S(?<n>\d+)\}/
  @split_at 5

  @type mint :: (String.t(), pos_integer() -> [String.t()])

  @impl true
  def findings(root) do
    tree = Tree.load(root)

    for {capability, path, body} <- tree.specs,
        finding <- pending(path, body, capability) ++ long(path, body),
        do: finding
  end

  defp pending(path, body, capability) do
    for {at, edit} <- body |> edits(capability, &placeholders/2) |> Enum.sort(),
        do: %Finding{
          rule: "hygiene",
          file: path,
          line: at + 1,
          message:
            case edit do
              {:id, _} ->
                "a requirement heading with no id; `mix gatehouse.openspec.hygiene` gives it one"

              {:anchor, _} ->
                "a scenario heading with no anchor; `mix gatehouse.openspec.hygiene` gives it one"
            end
        }
  end

  defp long(path, body) do
    for {heading, count} <- split_candidates(body),
        do: %Finding{
          rule: "hygiene",
          file: path,
          message:
            "#{heading} states #{count} normative sentences, over #{@split_at}: a split candidate",
          advisory: true
        }
  end

  @doc "Rewrites each living spec under `root` whose headings need an id or an anchor; returns the paths written."
  @spec write(Path.t()) :: [String.t()]
  def write(root) do
    tree = Tree.load(root)

    mint = fn namespace, count ->
      case Gatehouse.OpenSpec.IdNext.next(namespace, count, root, tree.dir) do
        {:ok, ids} -> ids
        {:error, message} -> Mix.raise("openspec hygiene: " <> message)
      end
    end

    for {capability, path, body} <- tree.specs,
        text = rewrite(body, capability, mint),
        text != body do
      File.write!(Path.join(root, path), text)
      path
    end
  end

  # Each requirement in `text` whose body states more than five normative
  # sentences, as `{id_or_title, count}`.
  @doc false
  @spec split_candidates(String.t()) :: [{String.t(), pos_integer()}]
  def split_candidates(text) do
    {done, current} =
      text
      |> String.split("\n")
      |> Enum.reduce({[], nil}, fn line, {done, current} ->
        cond do
          Regex.match?(@requirement, line) -> {close(done, current), {line, []}}
          Regex.match?(~r/^\#{1,4} /, line) -> {close(done, current), nil}
          current == nil -> {done, nil}
          true -> {done, {elem(current, 0), [line | elem(current, 1)]}}
        end
      end)

    done |> close(current) |> Enum.reverse()
  end

  defp close(done, nil), do: done

  defp close(done, {heading, body}) do
    count = body |> Enum.reverse() |> Gatehouse.OpenSpec.ObligationLock.normative() |> length()

    if count > @split_at,
      do: [{id(heading) || Regex.named_captures(@requirement, heading)["title"], count} | done],
      else: done
  end

  defp placeholders(namespace, count), do: for(n <- 1..count, do: "#{namespace}/FR-#{n}")

  # One spec's `text` rewritten. `mint.(namespace, count)` returns `count` free
  # requirement ids of `namespace`, called once per spec when an id is needed.
  @doc false
  @spec rewrite(String.t(), String.t(), mint()) :: String.t()
  def rewrite(text, capability, mint) do
    edits = edits(text, capability, mint)

    text
    |> String.split("\n")
    |> Enum.with_index()
    |> Enum.map_join("\n", fn {line, i} -> edit(line, edits[i]) end)
  end

  defp edits(text, capability, mint) do
    lines = String.split(text, "\n")
    requirements = requirements(lines)

    needing =
      Enum.count(requirements, fn {_, id, scenarios} ->
        id == nil and unanchored?(lines, scenarios)
      end)

    fresh = if needing > 0, do: mint.(namespace(text, capability), needing), else: []

    {edits, _} =
      Enum.flat_map_reduce(requirements, fresh, fn {at, id, scenarios}, fresh ->
        cond do
          not unanchored?(lines, scenarios) ->
            {[], fresh}

          id != nil ->
            {scenario_edits(lines, id, scenarios), fresh}

          true ->
            {[{at, :id, hd(fresh)} | scenario_edits(lines, hd(fresh), scenarios)], tl(fresh)}
        end
      end)

    Map.new(edits, fn {at, kind, value} -> {at, {kind, value}} end)
  end

  defp namespace(text, capability) do
    case Regex.scan(@heading_ns, text, capture: ["ns"]) do
      [] ->
        capability

      found ->
        found |> List.flatten() |> Enum.frequencies() |> Enum.max_by(&elem(&1, 1)) |> elem(0)
    end
  end

  defp edit(line, nil), do: line

  defp edit(line, {:id, id}) do
    %{"title" => title} = Regex.named_captures(@requirement, line)
    "### Requirement: `#{id}` — #{title}"
  end

  defp edit(line, {:anchor, anchor}), do: String.trim_trailing(line) <> " {##{anchor}}"

  defp unanchored?(lines, scenarios),
    do: Enum.any?(scenarios, &(not Regex.match?(@anchor, Enum.at(lines, &1))))

  defp scenario_edits(lines, id, scenarios) do
    taken =
      for at <- scenarios,
          [_, n] <- Regex.scan(@scenario_n, Enum.at(lines, at)),
          do: String.to_integer(n)

    free = Stream.iterate(Enum.max(taken, fn -> 0 end) + 1, &(&1 + 1))

    scenarios
    |> Enum.reject(&Regex.match?(@anchor, Enum.at(lines, &1)))
    |> Enum.zip(free)
    |> Enum.map(fn {at, n} -> {at, :anchor, "#{id}/S#{n}"} end)
  end

  # Each requirement as `{heading_line, id_or_nil, scenario_heading_lines}`,
  # outside fenced code.
  defp requirements(lines) do
    lines
    |> Enum.with_index()
    |> Enum.reduce({[], false}, fn {line, i}, {acc, fenced} ->
      cond do
        String.starts_with?(String.trim_leading(line), "```") -> {acc, not fenced}
        fenced -> {acc, true}
        Regex.match?(@requirement, line) -> {[{i, id(line), []} | acc], false}
        String.starts_with?(line, "#### Scenario:") -> {add_scenario(acc, i), false}
        Regex.match?(~r/^\#{1,3} /, line) -> {[:closed | acc], false}
        true -> {acc, false}
      end
    end)
    |> elem(0)
    |> Enum.reject(&(&1 == :closed))
    |> Enum.map(fn {at, id, scenarios} -> {at, id, Enum.reverse(scenarios)} end)
    |> Enum.reverse()
  end

  defp add_scenario([{at, id, scenarios} | rest], i), do: [{at, id, [i | scenarios]} | rest]
  defp add_scenario(acc, _i), do: acc

  defp id(line) do
    case Regex.named_captures(@id, line) do
      %{"id" => id} -> id
      nil -> nil
    end
  end
end
