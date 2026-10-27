defmodule Lagrange.Engine.ProjectPlan.Steps do
  @moduledoc """
  The coder's build steps (`agents/FR-332`): a `key`, a `label` in the
  person's language, a `detail` for engineers, and the `plan_items` it
  delivers, by plan key.

  Nothing is refused. A step naming a plan key the plan does not hold is
  kept and the key recorded under `"unknown_items"`: an item the build had to
  add is a fact for the next revision. A plan item the person dropped
  (the kept plan's `dropped` keys) is taken off its step and recorded under
  `"dropped_items"`, and a step that delivered only dropped items is not
  built.
  """

  @typedoc "The plan a stage works against: its content, and the item keys dropped and known."
  @type kept :: %{content: map() | nil, dropped: [String.t()], known: [String.t()]}

  @key ~r/^[a-z][a-z0-9_]{0,39}$/

  @doc "The `steps` entry of a role's `OutputContract`."
  @spec contract_entry(keyword()) :: keyword()
  def contract_entry(opts \\ []) do
    [
      name: "steps",
      shape: ~s([{"key": "<a short key for the step: lowercase letters, digits and
                       underscores>",
                "label": "<what this step delivers, in the person's language and
                         plain product words: no file paths, no identifiers, no
                         framework names -- it is shown to the person who asked
                         for the work>",
                "detail": "<for the engineers: the files, modules and routes the
                          step touches>",
                "plan_items": ["<the key of each plan item this step delivers>"]}])
    ] ++ opts
  end

  @doc """
  Reads `steps` as a model wrote them, against what the person kept. Returns
  the steps in the one shape, and a map of what was recorded about them
  (`"unknown_items"`, `"dropped_items"`), empty when there is nothing to say.
  """
  @spec normalise(term(), kept()) :: {[map()], map()}
  def normalise(steps, %{known: known, dropped: dropped}) do
    read =
      steps
      |> List.wrap()
      |> Enum.with_index(1)
      |> Enum.flat_map(fn {step, index} -> step(step, index) end)

    kept = Enum.reject(read, &delivers_only?(&1, dropped))

    steps = Enum.map(kept, &Map.update!(&1, "plan_items", fn items -> items -- dropped end))
    items = Enum.flat_map(read, & &1["plan_items"])

    notes =
      %{
        "unknown_items" => if(known == [], do: [], else: Enum.uniq(items -- known)),
        "dropped_items" => Enum.uniq(Enum.filter(items, &(&1 in dropped)))
      }
      |> Enum.reject(fn {_name, keys} -> keys == [] end)
      |> Map.new()

    {steps, notes}
  end

  # A label is the person's voice and a detail the engineers'; each falls back
  # only to the older field of its own voice, never to the other's.
  defp step(%{} = step, index) do
    label = text(step["label"]) || text(step["summary"])

    if label do
      [
        %{
          "key" => key(step["key"] || step["id"], index),
          "label" => label,
          "detail" => text(step["detail"]) || text(step["rationale"]) || "",
          "plan_items" => items(step["plan_items"])
        }
      ]
    else
      []
    end
  end

  defp step(label, index) when is_binary(label), do: step(%{"label" => label}, index)
  defp step(_unreadable, _index), do: []

  defp delivers_only?(%{"plan_items" => [_ | _] = items}, dropped),
    do: Enum.all?(items, &(&1 in dropped))

  defp delivers_only?(_step, _dropped), do: false

  defp key(key, index) when is_binary(key) do
    if Regex.match?(@key, key), do: key, else: "s#{index}"
  end

  defp key(_none, index), do: "s#{index}"

  defp items(items) when is_list(items), do: for(item <- items, is_binary(item), do: item)
  defp items(_none), do: []

  defp text(value) when is_binary(value) do
    case String.trim(value) do
      "" -> nil
      text -> text
    end
  end

  defp text(_none), do: nil

  @doc """
  A stage's reply with its `steps` read into the one shape against what the
  person kept, and what was recorded about them under `"step_notes"` (absent
  when there is nothing to say).
  """
  @spec put(map(), kept()) :: map()
  def put(%{"steps" => steps} = reply, kept) do
    {steps, notes} = normalise(steps, kept)

    reply
    |> Map.put("steps", steps)
    |> then(fn reply -> if notes == %{}, do: reply, else: Map.put(reply, "step_notes", notes) end)
  end

  def put(reply, _kept), do: reply

  @doc """
  The project plan as a prompt section: its pages and features by key, its
  acceptance notes, and what the person dropped.
  """
  @spec instruction(kept()) :: String.t()
  def instruction(%{content: nil}), do: "(none -- the run works from the objective alone)"

  def instruction(%{content: content, dropped: dropped}) do
    parts =
      for part <- ~w(pages features data acceptance),
          items = List.wrap(content[part]),
          items != [] do
        lines =
          for %{"key" => key} = item <- items do
            words = item["label"] || item["detail"] || ""
            gone = if key in dropped, do: " (dropped by the person: do not build)", else: ""
            "- #{key}: #{words}#{gone}"
          end

        "#{part}:\n" <> Enum.join(lines, "\n")
      end

    case parts do
      [] -> "(none -- the run works from the objective alone)"
      parts -> Enum.join(parts, "\n\n")
    end
  end

  @doc "One step as a line of a role's prompt."
  @spec line(map()) :: String.t()
  def line(%{"label" => label} = step) do
    items =
      case step["plan_items"] do
        [_ | _] = keys -> " [delivers: #{Enum.join(keys, ", ")}]"
        _none -> ""
      end

    detail =
      case step["detail"] do
        detail when is_binary(detail) and detail != "" -> " -- #{detail}"
        _none -> ""
      end

    "- #{Map.get(step, "key", "?")}: #{label}#{detail}#{items}"
  end

  def line(%{"summary" => summary} = step), do: "- #{Map.get(step, "id", "?")}: #{summary}"
  def line(step), do: "- #{inspect(step)}"
end
