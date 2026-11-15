# Proves a capability split moves requirement blocks byte for byte.
#
# Usage: elixir ops/scripts/check_split.exs CHANGE
#
# Checks, for the deltas of openspec/changes/CHANGE:
#   1. every ADDED block equals the living block of the same id in
#      openspec/specs/testing/spec.md byte for byte (the last block of a file
#      compares with its trailing newlines collapsed to one blank line, since
#      the end of a file has no following heading);
#   2. every REMOVED id has exactly one ADDED block;
#   3. no id is ADDED to two capabilities;
#   4. no id of split-the-testing-capability is moved.
# Exits 0 when all hold, else 1 naming each id.

defmodule CheckSplit do
  @heading ~r/^### Requirement: `([^`]+)`/

  # Splits text into {id, block} pairs; a block runs from its heading to the
  # next requirement heading or level-2 heading, trailing blank lines included.
  def blocks(text) do
    lines = String.split(text, ~r/(?<=\n)/, trim: true)

    {acc, cur} =
      Enum.reduce(lines, {[], nil}, fn line, {acc, cur} ->
        cond do
          String.starts_with?(line, "### Requirement:") -> {push(acc, cur), [line]}
          String.starts_with?(line, "## ") -> {push(acc, cur), nil}
          cur -> {acc, [line | cur]}
          true -> {acc, nil}
        end
      end)

    acc |> push(cur) |> Enum.reverse()
  end

  defp push(acc, nil), do: acc

  defp push(acc, cur) do
    block = cur |> Enum.reverse() |> IO.iodata_to_binary()
    [{id(block), block} | acc]
  end

  defp id(block) do
    [_, id] = Regex.run(@heading, block)
    id
  end

  def section(text, header) do
    case String.split(text, header <> "\n", parts: 2) do
      [_, rest] -> rest
      _ -> ""
    end
  end

  def norm_last(blocks) do
    case Enum.reverse(blocks) do
      [] -> []
      [{id, b} | rest] -> Enum.reverse([{id, String.trim_trailing(b, "\n") <> "\n\n"} | rest])
    end
  end
end

[change] = System.argv()
root = Path.expand("openspec/changes/#{change}")
living_text = File.read!("openspec/specs/testing/spec.md")
living_blocks = living_text |> CheckSplit.section("## Requirements") |> CheckSplit.blocks()
living = Map.new(living_blocks)
last_living = elem(List.last(living_blocks), 0)

removed =
  File.read!(Path.join(root, "specs/testing/spec.md"))
  |> CheckSplit.section("## REMOVED Requirements")
  |> CheckSplit.blocks()
  |> Enum.map(&elem(&1, 0))

added =
  for dir <- Path.wildcard(Path.join(root, "specs/*")),
      cap = Path.basename(dir),
      cap != "testing",
      reduce: [] do
    acc ->
      bs =
        File.read!(Path.join(dir, "spec.md"))
        |> CheckSplit.section("## ADDED Requirements")
        |> CheckSplit.blocks()
        |> CheckSplit.norm_last()

      acc ++ Enum.map(bs, fn {id, b} -> {cap, id, b} end)
  end

errors = []

errors =
  errors ++
    for {cap, id, b} <- added,
        live = Map.get(living, id),
        live == nil or
          if(id == last_living, do: String.trim_trailing(live, "\n"), else: live) !=
            if(id == last_living, do: String.trim_trailing(b, "\n"), else: b),
        do:
          if(live == nil,
            do: "#{id} (#{cap}): no living block",
            else: "#{id} (#{cap}): byte difference from the living block"
          )

counts = Enum.frequencies_by(added, &elem(&1, 1))

errors =
  errors ++
    for id <- removed,
        Map.get(counts, id, 0) != 1,
        do: "#{id}: REMOVED but ADDED #{Map.get(counts, id, 0)} times"

errors =
  errors ++
    for {id, n} <- counts, n > 1, do: "#{id}: ADDED to #{n} capabilities"

errors =
  errors ++
    for id <- Enum.map(added, &elem(&1, 1)) -- removed,
        do: "#{id}: ADDED but not REMOVED from testing"

other = Path.expand("openspec/changes/split-the-testing-capability/specs/gates/spec.md")

other_ids =
  case File.read(other) do
    {:ok, t} ->
      t
      |> CheckSplit.section("## ADDED Requirements")
      |> CheckSplit.blocks()
      |> Enum.map(&elem(&1, 0))

    _ ->
      []
  end

errors =
  errors ++
    for id <- other_ids,
        Map.has_key?(counts, id),
        do: "#{id}: moved by split-the-testing-capability too"

case errors do
  [] ->
    IO.puts(
      "ok: #{length(added)} blocks moved byte for byte, #{length(removed)} removed, #{length(other_ids)} ids of split-the-testing-capability untouched"
    )

  _ ->
    Enum.each(errors, &IO.puts(:stderr, &1))
    System.halt(1)
end
