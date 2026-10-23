defmodule Gatehouse.Graph.Baseline do
  @moduledoc """
  The row-keyed edge baseline: one tab-separated `from`, `to`, `count` line
  per edge, sorted, so a drift shows in `git diff` as the edges that changed.
  `lowered/2` is what `--write` writes: it only lowers.
  """

  @doc "The counts map of a baseline's `text`, `#` lines skipped."
  def read(text) do
    text
    |> String.split("\n", trim: true)
    |> Enum.reject(&String.starts_with?(&1, "#"))
    |> Map.new(fn line ->
      [from, to, count | _annotation] = String.split(line, "\t")
      {{from, to}, String.to_integer(count)}
    end)
  end

  @doc "`header` then one `from<TAB>to<TAB>count` line per edge of `counts`, sorted."
  def write(header, counts) do
    header <>
      Enum.map_join(Enum.sort(counts), "", fn {{from, to}, count} ->
        "#{from}\t#{to}\t#{count}\n"
      end)
  end

  @doc """
  `measured` against `baseline`, as `{over, under}`: `over` holds
  `{from, to, was, now}` for each edge new to the baseline (`was` is `nil`)
  or above its count, `under` each edge below its count or gone.
  """
  def compare(baseline, measured) do
    over =
      for {{from, to}, now} <- Enum.sort(measured),
          {was} = {Map.get(baseline, {from, to})},
          is_nil(was) or now > was,
          do: {from, to, was, now}

    under =
      for {{from, to}, was} <- Enum.sort(baseline),
          now = Map.get(measured, {from, to}, 0),
          now < was,
          do: {from, to, was, now}

    {over, under}
  end

  @doc "Each edge of `baseline` at the lower of its and the measured count; vanished edges dropped, new ones left out."
  def lowered(baseline, measured) do
    for {edge, was} <- baseline,
        now = Map.get(measured, edge, 0),
        now > 0,
        into: %{},
        do: {edge, min(was, now)}
  end
end
