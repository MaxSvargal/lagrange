defmodule Gatehouse.OpenSpec.PersonQueue.Render do
  @moduledoc """
  The person items of `Gatehouse.OpenSpec.PersonQueue` as text grouped by
  type, as JSON, or as one question (`verification/FR-1120`).
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.PersonQueue

  @reply ~s|Reply "all as recommended", or give the numbers you answer differently.|

  @doc "`items` as text grouped by type, or as JSON."
  @spec render([PersonQueue.item()], :text | :json) :: String.t()
  def render(items, :json), do: JSON.encode!(%{items: items})

  def render([], :text), do: "no person items"

  def render(items, :text) do
    {asked, unasked} = Enum.split_with(items, & &1.recommendation)

    unasked_group =
      if unasked == [],
        do: [],
        else: [
          "needs a recommendation (#{length(unasked)})\n" <>
            Enum.map_join(unasked, "\n", &render_item/1)
        ]

    asked
    |> Enum.group_by(& &1.type)
    |> Enum.sort_by(fn {type, _} -> PersonQueue.type_rank(type) end)
    |> Enum.map(fn {type, list} ->
      "#{type} (#{length(list)})\n" <> Enum.map_join(list, "\n", &render_item/1)
    end)
    |> then(&Enum.join(unasked_group ++ &1, "\n\n"))
  end

  @doc """
  `items` as one question (`verification/FR-1120`): a line counting the
  items per blast radius and those still needing a recommendation, each
  recommended item numbered, critical first and then by due date, and the
  reply line. An item with no recommendation is counted, not asked.
  """
  @spec question([PersonQueue.item()]) :: String.t()
  def question(items) do
    {asked, unasked} = Enum.split_with(items, & &1.recommendation)

    asked =
      Enum.sort_by(
        asked,
        &{PersonQueue.radius_rank(&1.blast_radius), &1.due || "~", PersonQueue.type_rank(&1.type),
         &1.anchor}
      )

    counts = Enum.frequencies_by(asked, & &1.blast_radius)

    head =
      "#{length(asked)} #{if length(asked) == 1, do: "decision", else: "decisions"}: " <>
        Enum.map_join(PersonQueue.radii(), ", ", &"#{Map.get(counts, &1, 0)} #{&1}") <>
        case length(unasked) do
          0 -> ""
          1 -> "; 1 needs a recommendation first"
          n -> "; #{n} need a recommendation first"
        end

    numbered =
      for {item, n} <- Enum.with_index(asked, 1),
          do:
            "#{n}. [#{item.blast_radius}] #{item.reason} - recommended: #{item.recommendation} (#{item.id})"

    Enum.join([head | numbered] ++ if(asked == [], do: [], else: [@reply]), "\n")
  end

  defp branches(names) when length(names) > 4,
    do: "#{names |> Enum.take(3) |> Enum.join(", ")} and #{length(names) - 3} more"

  defp branches(names), do: Enum.join(names, ", ")

  defp render_item(item) do
    [
      "  #{item.id}  [#{item.blast_radius}] #{item.anchor}",
      item.recommendation && "    recommended: #{item.recommendation}",
      "    why: #{item.reason}",
      item.due && "    due: #{item.due}",
      item.covers != [] && "    covers: #{Enum.join(item.covers, ", ")}",
      Map.get(item, :branches, []) != [] && "    on: #{branches(item.branches)}",
      Map.get(item, :note) && "    note: #{item.note}",
      "    run: #{item.command || "none in this repository; tick the task when done"}"
    ]
    |> Enum.filter(&is_binary/1)
    |> Enum.join("\n")
  end
end
