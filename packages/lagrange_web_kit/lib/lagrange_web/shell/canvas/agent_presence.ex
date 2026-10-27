defmodule LagrangeWeb.Shell.Canvas.AgentPresence do
  @moduledoc """
  Which agents have a cursor on the canvas, and each one's name, tone, target
  card and drift (`studio/FR-294`). Pure and socket-free. The lanes' names
  are the product's; the six tones are the shell's.
  """
  @moduledoc tier: :internal

  @tones ~w(pink cyan orange green yellow turquoise)

  @coder {"Coder", "celery"}

  @type presence :: %{
          key: String.t(),
          role: :designer | :coder,
          name: String.t(),
          tone: String.t(),
          slot: non_neg_integer(),
          target_item_id: String.t(),
          drift: %{x: String.t(), y: String.t(), phase: String.t()}
        }

  @doc "The designer slots `names` fill, then the coder's, as `{name, tone}`."
  @spec slots([String.t()]) :: [{String.t(), String.t()}]
  def slots(names), do: lanes(names) ++ [@coder]

  @doc "A designer's tone, by name among `names`; nil for a name no designer has."
  @spec tone(String.t() | nil, [String.t()]) :: String.t() | nil
  def tone(name, names),
    do: Enum.find_value(lanes(names), fn {slot, tone} -> slot == name && tone end)

  defp lanes(names), do: Enum.zip(names, @tones)

  @doc """
  Presences for `items` (canvas order), the variant ids whose lanes are
  working, the coder's target card id or `nil`, and the lanes' `names`.

  A lane's slot is its index among its run's items; a slot already held by an
  earlier working lane probes to the next free one.
  """
  @spec derive([map()], Enumerable.t(), String.t() | nil, [String.t()]) :: [presence()]
  def derive(items, working, coder_target, names) do
    working = MapSet.new(working)
    slots = lanes(names)

    {designers, _taken} =
      items
      |> lane_indices()
      |> Enum.filter(fn {item, _index} -> MapSet.member?(working, item.variant_id) end)
      |> Enum.map_reduce(MapSet.new(), fn {item, index}, taken ->
        slot = probe(rem(index, length(slots)), taken, length(slots))
        {name, tone} = Enum.at(slots, slot)
        {designer(item, slot, name, tone), MapSet.put(taken, slot)}
      end)

    designers ++ coder(coder_target, length(slots))
  end

  defp lane_indices(items) do
    items
    |> Enum.filter(&(&1.kind == :design_page))
    |> Enum.map_reduce(%{}, fn item, seen ->
      index = Map.get(seen, item.run_id, 0)
      {{item, index}, Map.put(seen, item.run_id, index + 1)}
    end)
    |> elem(0)
  end

  defp probe(slot, taken, count) do
    0..(count - 1)
    |> Enum.map(&rem(slot + &1, count))
    |> Enum.find(slot, &(not MapSet.member?(taken, &1)))
  end

  defp designer(item, slot, name, tone) do
    key = "lane-" <> item.variant_id

    %{
      key: key,
      role: :designer,
      name: name,
      tone: tone,
      slot: slot,
      target_item_id: item.id,
      drift: drift(key)
    }
  end

  defp coder(nil, _lanes), do: []

  defp coder(target, lanes) do
    {name, tone} = @coder

    [
      %{
        key: "coder",
        role: :coder,
        name: name,
        tone: tone,
        slot: lanes,
        target_item_id: target,
        drift: drift("coder")
      }
    ]
  end

  defp drift(key) do
    hash = :erlang.phash2(key, 1_000_000)

    %{
      x: seconds(3.4 + rem(hash, 9) * 0.13),
      y: seconds(4.9 + rem(div(hash, 9), 11) * 0.11),
      phase: seconds(-rem(div(hash, 693), 50) * 0.1)
    }
  end

  defp seconds(value), do: :erlang.float_to_binary(value * 1.0, decimals: 2) <> "s"
end
