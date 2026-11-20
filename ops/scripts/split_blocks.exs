# Shared by check_split.exs and split_specs.exs: reads requirement blocks of a spec.

defmodule SplitBlocks do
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

  def id(block) do
    [_, id] = Regex.run(@heading, block)
    id
  end

  # The text of one level-2 section, up to the next level-2 heading.
  def section(text, header) do
    case String.split(text, header <> "\n", parts: 2) do
      [_, rest] -> rest |> String.split(~r/^## /m, parts: 2) |> hd()
      _ -> ""
    end
  end

  def living(specs_dir) do
    for path <- Path.wildcard(Path.join(specs_dir, "*/spec.md")),
        ns = path |> Path.dirname() |> Path.basename(),
        into: %{} do
      bs = path |> File.read!() |> section("## Requirements") |> blocks()
      {ns, %{blocks: Map.new(bs), last: bs |> List.last() |> elem(0)}}
    end
  end

  def same?(live, block, last_in_delta?) do
    if last_in_delta?,
      do: String.trim_trailing(live, "\n") == String.trim_trailing(block, "\n"),
      else: live == block
  end
end
