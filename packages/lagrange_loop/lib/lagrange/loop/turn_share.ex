defmodule Lagrange.Loop.TurnShare do
  @moduledoc "Coder wall time over completed loop spans, by UTC end date (coding-loop/FR-728)."
  @moduledoc tier: :internal

  def days(dates, events) do
    {_, spans} = Enum.reduce(events, {%{}, %{}}, &count/2)
    rows = Enum.map(dates, &Map.get(spans, &1, {0, 0}))
    Enum.map(rows ++ [Enum.reduce(rows, {0, 0}, &add/2)], &share/1)
  end

  defp count(%{loop_id: nil}, state), do: state

  defp count(%{kind: kind, loop_id: id, inserted_at: at}, {open, spans})
       when kind in ["loop_started", "wake_started"] do
    {Map.put(open, id, {at, 0}), spans}
  end

  defp count(%{kind: "turn", loop_id: id, data: %{"wall_ms" => ms}}, {open, spans})
       when is_map_key(open, id) and is_number(ms) and ms >= 0 do
    {Map.update!(open, id, fn {start, turns} -> {start, turns + ms} end), spans}
  end

  defp count(%{kind: kind, loop_id: id, inserted_at: at}, {open, spans})
       when kind in ["loop_ended", "stopped", "crashed"] and is_map_key(open, id) do
    {{start, turns}, rest} = Map.pop(open, id)
    duration = DateTime.diff(at, start, :millisecond)
    row = {turns, duration}

    if duration > 0,
      do: {rest, Map.update(spans, DateTime.to_date(at), row, &add(&1, row))},
      else: {rest, spans}
  end

  defp count(_, state), do: state
  defp add({a, b}, {c, d}), do: {a + c, b + d}
  defp share({_, 0}), do: %{"turn_share" => nil}
  defp share({turns, ms}), do: %{"turn_share" => Float.round(100 * turns / ms, 1)}
end
