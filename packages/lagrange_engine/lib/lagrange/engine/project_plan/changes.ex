defmodule Lagrange.Engine.ProjectPlan.Changes do
  @moduledoc """
  Applies a stage's `plan_changes` to a project plan (`agents/FR-287`). Pure: answers the next plan and the changes it dropped,
  each `%{"change", "reason"}`, so a bad change never stops the rest.

  A change is `add` (a new item in `pages`, `features`, `data` or
  `acceptance`, with both voices), `drop` (a key and a reason) or `change`
  (a key and its new label or detail). `drop` and `change` find the key in
  `"part"`, or in the one part that holds it. A dropped page or feature
  keeps its key, marked `"dropped"`; elsewhere a drop removes the item.
  """
  @moduledoc tier: :internal

  alias Lagrange.Engine.ProjectPlan.Shape

  @addable ~w(pages features data acceptance)
  @marked ~w(pages features)

  @doc "The plan after `changes`, and the changes dropped with why."
  @spec apply_all(map() | nil, term()) :: {Shape.plan(), [map()]}
  def apply_all(content, changes) do
    {plan, _dropped} = Shape.normalise(content || %{})

    case changes do
      list when is_list(list) ->
        {plan, dropped} = Enum.reduce(list, {plan, []}, &step/2)
        {plan, Enum.reverse(dropped)}

      nil ->
        {plan, []}

      other ->
        {plan, [%{"change" => other, "reason" => "not_a_list"}]}
    end
  end

  defp step(change, {plan, dropped}) do
    case one(plan, change) do
      {:ok, plan} -> {plan, dropped}
      {:error, reason} -> {plan, [%{"change" => change, "reason" => reason} | dropped]}
    end
  end

  defp one(plan, %{"op" => "add", "part" => part} = change) when part in @addable do
    with {:ok, item} <- new_item(part, change) do
      if Enum.any?(plan[part], &(&1["key"] == item["key"])),
        do: {:error, "duplicate_key"},
        else: {:ok, Map.update!(plan, part, &(&1 ++ [item]))}
    end
  end

  defp one(_plan, %{"op" => "add"}), do: {:error, "unknown_part"}

  defp one(plan, %{"op" => "drop"} = change) do
    with {:ok, part} <- locate(plan, change),
         {:ok, reason} <- text(change["reason"], "no_reason") do
      {:ok, Map.update!(plan, part, &drop(&1, part, change["key"], reason))}
    end
  end

  defp one(plan, %{"op" => "change"} = change) do
    with {:ok, part} <- locate(plan, change),
         {:ok, fields} <- edits(part, change) do
      {:ok, Map.update!(plan, part, &edit(&1, change["key"], fields))}
    end
  end

  defp one(_plan, %{"op" => _op}), do: {:error, "unknown_op"}
  defp one(_plan, _change), do: {:error, "not_a_change"}

  defp new_item(part, change) do
    with {:ok, _detail} <- text(change["detail"], "no_detail") do
      case Shape.normalise(%{part => [Map.drop(change, ["op", "part"])]}) do
        {%{^part => [item]}, []} -> {:ok, item}
        {_plan, [%{"reason" => reason}]} -> {:error, reason}
      end
    end
  end

  defp locate(plan, %{"key" => key, "part" => part}) when is_binary(part) do
    if Enum.any?(Map.get(plan, part, []), &(&1["key"] == key)),
      do: {:ok, part},
      else: {:error, "unknown_key"}
  end

  defp locate(plan, %{"key" => key}) when is_binary(key) do
    case for({part, items} <- plan, Enum.any?(items, &(&1["key"] == key)), do: part) do
      [part] -> {:ok, part}
      [] -> {:error, "unknown_key"}
      _several -> {:error, "ambiguous_key"}
    end
  end

  defp locate(_plan, _change), do: {:error, "no_key"}

  defp edits(part, change) do
    fields = Map.take(change, ["label", "detail"])

    cond do
      fields == %{} ->
        {:error, "no_edit"}

      not Enum.all?(fields, fn {_field, value} -> match?({:ok, _}, text(value, nil)) end) ->
        {:error, "empty_voice"}

      true ->
        probe = Map.merge(%{"key" => change["key"], "label" => "x"}, fields)

        case Shape.normalise(%{part => [probe]}) do
          {_plan, []} ->
            {:ok, Map.new(fields, fn {field, value} -> {field, String.trim(value)} end)}

          {_plan, [%{"reason" => reason}]} ->
            {:error, reason}
        end
    end
  end

  defp drop(items, part, key, reason) when part in @marked,
    do: Enum.map(items, &if(&1["key"] == key, do: Map.put(&1, "dropped", reason), else: &1))

  defp drop(items, _part, key, _reason), do: Enum.reject(items, &(&1["key"] == key))

  defp edit(items, key, fields),
    do: Enum.map(items, &if(&1["key"] == key, do: Map.merge(&1, fields), else: &1))

  defp text(value, reason) when is_binary(value) do
    case String.trim(value) do
      "" -> {:error, reason}
      text -> {:ok, text}
    end
  end

  defp text(_value, reason), do: {:error, reason}
end
