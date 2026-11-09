defmodule Gatehouse.OpenSpec.Show do
  @moduledoc """
  One requirement, one scenario or one capability's index of the living specs,
  with the tests that link each scenario (`verification/FR-080`).
  """

  alias Gatehouse.OpenSpec.{ScenarioLinks, Tree}

  @requirement ~r/^###\s+Requirement:\s*`([^`]+)`\s*(?:—|-)?\s*(.*)$/
  @scenario ~r/^####\s+Scenario:.*\{#([^}\s]+)\}/
  @scenario_suffix ~r{/S\d+$}

  @doc """
  The text for `query` (a requirement id, a scenario id or a capability), as
  `{:ok, text}`, or `{:error, message}` naming the nearest ids.
  """
  @spec render(Path.t(), String.t()) :: {:ok, String.t()} | {:error, String.t()}
  def render(root, query) do
    tree = Tree.load(root)
    requirements = Enum.flat_map(tree.specs, &requirements/1)

    cond do
      capability = Enum.find(tree.specs, fn {cap, _, _} -> cap == query end) ->
        {:ok, index(capability)}

      req = Enum.find(requirements, &(&1.id == query)) ->
        {:ok, requirement(root, tree, req, req.scenarios)}

      req = Enum.find(requirements, &(&1.id == Regex.replace(@scenario_suffix, query, ""))) ->
        case Enum.filter(req.scenarios, &(&1.id == query)) do
          [] -> {:error, unknown(query, requirements)}
          scenarios -> {:ok, requirement(root, tree, %{req | body: []}, scenarios)}
        end

      true ->
        {:error, unknown(query, requirements)}
    end
  end

  @doc """
  The scenario `id` of a living spec or an active change's delta, as
  `%{id:, title:, lines:}` with its step lines, or `nil`.
  """
  @spec scenario(Path.t(), String.t()) ::
          %{id: String.t(), title: String.t(), lines: [String.t()]} | nil
  def scenario(root, id) do
    tree = Tree.load(root)

    (tree.specs ++ Enum.flat_map(tree.changes, & &1.deltas))
    |> Enum.find_value(fn spec ->
      spec |> requirements() |> Enum.flat_map(& &1.scenarios) |> Enum.find(&(&1.id == id))
    end)
    |> case do
      nil ->
        nil

      %{lines: [head | steps]} ->
        [_, title] = Regex.run(~r/^####\s+Scenario:\s*(.*?)\s*\{#/, head)

        %{
          id: id,
          title: title,
          lines: for(line <- steps, String.trim(line) != "", do: String.trim_trailing(line))
        }
    end
  end

  defp requirements({_cap, path, body}) do
    body
    |> String.split("\n")
    |> Enum.chunk_while(nil, &chunk/2, &{:cont, &1, nil})
    |> Enum.reject(&is_nil/1)
    |> Enum.map(&parse(&1, path))
  end

  defp chunk(line, acc) do
    cond do
      match = Regex.run(@requirement, line) ->
        emit(acc, %{match: match, lines: [line]})

      acc != nil and Regex.match?(~r/^\#{1,3}\s/, line) ->
        emit(acc, nil)

      acc != nil ->
        {:cont, %{acc | lines: [line | acc.lines]}}

      true ->
        {:cont, nil}
    end
  end

  defp emit(nil, next), do: {:cont, next}
  defp emit(acc, next), do: {:cont, acc, next}

  defp parse(%{match: [_, id, title], lines: lines}, path) do
    [header | rest] = lines |> Enum.reverse() |> trim_trailing_blank()
    {body, scenario_lines} = Enum.split_while(rest, &(not Regex.match?(@scenario, &1)))

    scenarios =
      scenario_lines
      |> Enum.chunk_while([], &scenario_chunk/2, &{:cont, Enum.reverse(&1), []})
      |> Enum.reject(&(&1 == []))
      |> Enum.map(fn [head | _] = block ->
        [_, sid] = Regex.run(@scenario, head)
        %{id: sid, lines: trim_trailing_blank(block)}
      end)

    %{id: id, title: title, path: path, header: header, body: body, scenarios: scenarios}
  end

  defp scenario_chunk(line, acc) do
    if Regex.match?(@scenario, line) and acc != [],
      do: {:cont, Enum.reverse(acc), [line]},
      else: {:cont, [line | acc]}
  end

  defp trim_trailing_blank(lines),
    do: lines |> Enum.reverse() |> Enum.drop_while(&(String.trim(&1) == "")) |> Enum.reverse()

  defp index({cap, path, _} = spec) do
    rows =
      for req <- requirements(spec),
          do: "#{req.id}  #{req.title}  (#{length(req.scenarios)} scenarios)"

    Enum.join(["# #{cap} (#{path})" | rows], "\n") <> "\n"
  end

  defp requirement(root, tree, req, scenarios) do
    links = ScenarioLinks.linking_tests(root, Enum.map(scenarios, & &1.id))

    scenario_text =
      for s <- scenarios do
        tests =
          case links[s.id] do
            [] -> ["  Linked tests: unlinked"]
            found -> ["  Linked tests:" | for({f, l} <- found, do: "  - #{f}:#{l}")]
          end

        Enum.join(s.lines ++ tests, "\n")
      end

    changes =
      for change <- tree.changes,
          Enum.any?(change.deltas, fn {_, _, body} -> String.contains?(body, "`#{req.id}`") end),
          do: change.id

    footer =
      ["Spec: #{req.path}"] ++
        if(changes == [], do: [], else: ["Active changes: " <> Enum.join(changes, ", ")])

    [Enum.join([req.header | req.body], "\n") | scenario_text]
    |> Enum.concat([Enum.join(footer, "\n")])
    |> Enum.map(&String.trim_trailing/1)
    |> Enum.join("\n\n")
    |> Kernel.<>("\n")
  end

  defp unknown(query, requirements) do
    {ns, n} = number(Regex.replace(@scenario_suffix, query, ""))

    nearest =
      requirements
      |> Enum.map(&{&1.id, number(&1.id)})
      |> Enum.filter(fn {_, {rns, rn}} -> rns == ns and rn != nil and n != nil end)
      |> Enum.sort_by(fn {id, {_, rn}} -> {abs(rn - n), id} end)
      |> Enum.take(3)
      |> Enum.map(&elem(&1, 0))

    case nearest do
      [] -> "#{query} is no requirement, scenario or capability of the living specs"
      ids -> "#{query} is in no living spec; nearest: #{Enum.join(ids, ", ")}"
    end
  end

  defp number(id) do
    case Regex.run(~r{^(.*)[/-]FR-(\d+)}, id) do
      [_, ns, n] -> {ns, String.to_integer(n)}
      _ -> {id, nil}
    end
  end
end
