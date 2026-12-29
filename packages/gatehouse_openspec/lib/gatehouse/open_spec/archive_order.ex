defmodule Gatehouse.OpenSpec.ArchiveOrder do
  @moduledoc """
  The order a batch of changes was archived in, read from their deltas and
  the specs the batch left (`verification/FR-10637`): `openspec archive`
  refuses a delta whose requirement is not there yet, appends the ADDED
  requirements in archive order and keeps the last MODIFIED text.
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.ArchiveReady

  @section ~r/^##\s+(ADDED|MODIFIED|REMOVED|RENAMED)\s+Requirements.*$/m
  @block ~r/^(?=###\s+Requirement:)/m
  @title ~r/\A###\s+Requirement:\s+(.+?)[ \t]*$/m
  @renamed ~r/FROM:\s*`?###\s+Requirement:\s+(.+?)`?\s*$\s*^\s*-?\s*TO:\s*`?###\s+Requirement:\s+(.+?)`?\s*$/m

  @doc """
  The names of `changes`, each with its delta text by capability, in the
  order they were archived. `final` gives the spec of a capability after the
  batch, `""` when it has none. Changes nothing orders keep their place.
  """
  @spec of([{String.t(), %{String.t() => String.t()}}], (String.t() -> String.t())) ::
          [String.t()]
  def of(changes, final) do
    earlier =
      for({change, deltas} <- changes, {spec, body} <- deltas, do: {spec, {change, parse(body)}})
      |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
      |> Enum.flat_map(fn {spec, deltas} -> edges(deltas, blocks(final.(spec))) end)
      |> Enum.group_by(&elem(&1, 1), &elem(&1, 0))

    changes
    |> Enum.reduce({MapSet.new(), []}, fn {change, _}, walked ->
      visit(change, earlier, walked)
    end)
    |> elem(1)
    |> Enum.reverse()
  end

  # A cycle is cut where it is met: the replay judges the order it gets.
  defp visit(change, earlier, {seen, order}) do
    if change in seen do
      {seen, order}
    else
      {seen, order} =
        earlier
        |> Map.get(change, [])
        |> Enum.reduce({MapSet.put(seen, change), order}, &visit(&1, earlier, &2))

      {seen, [change | order]}
    end
  end

  # Pairs of changes, the one archived earlier first.
  defp edges(deltas, final) do
    renamed = for {_, delta} <- deltas, pair <- delta.renamed, into: %{}, do: pair
    given = by_title(deltas, &(titles(&1.added) ++ Enum.map(&1.renamed, fn {_, to} -> to end)))
    edited = by_title(deltas, &titles(&1.modified))
    ended = by_title(deltas, &(&1.removed ++ Enum.map(&1.renamed, fn {from, _} -> from end)))

    pairs(given, edited) ++
      pairs(given, ended) ++
      pairs(edited, ended) ++
      appended(deltas, final, renamed) ++ rewritten(deltas, Map.new(final), renamed)
  end

  defp by_title(deltas, titles) do
    for({change, delta} <- deltas, title <- titles.(delta), do: {title, change})
    |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
  end

  defp pairs(first, then) do
    for {title, changes} <- first, a <- changes, b <- Map.get(then, title, []), do: {a, b}
  end

  defp appended(deltas, final, renamed) do
    adder =
      for {change, delta} <- deltas, title <- titles(delta.added), into: %{} do
        {last_title(title, renamed), change}
      end

    for({title, _} <- final, change = adder[title], do: change)
    |> Enum.chunk_every(2, 1, :discard)
    |> Enum.map(&List.to_tuple/1)
  end

  defp rewritten(deltas, final, renamed) do
    writes =
      for {change, delta} <- deltas, {title, text} <- delta.added ++ delta.modified do
        {last_title(title, renamed), {change, text}}
      end

    for {title, writes} <- Enum.group_by(writes, &elem(&1, 0), &elem(&1, 1)),
        {kept, lost} = Enum.split_with(writes, fn {_, text} -> text == final[title] end),
        {last, _} <- kept,
        {before, _} <- lost,
        do: {before, last}
  end

  defp last_title(title, renamed) do
    case Map.pop(renamed, title) do
      {nil, _} -> title
      {next, rest} -> last_title(next, rest)
    end
  end

  defp parse(body) do
    [_ | sections] = Regex.split(@section, body, include_captures: true)

    sections =
      sections
      |> Enum.chunk_every(2)
      |> Enum.group_by(fn [heading, _] -> hd(Regex.run(~r/[A-Z]+/, heading)) end, &List.last/1)

    blocks = fn verb -> sections |> Map.get(verb, []) |> Enum.flat_map(&blocks/1) end

    %{
      added: blocks.("ADDED"),
      modified: blocks.("MODIFIED"),
      removed: titles(blocks.("REMOVED")),
      renamed:
        for text <- Map.get(sections, "RENAMED", []),
            [_, from, to] <- Regex.scan(@renamed, text) do
          {ArchiveReady.normalize(from), ArchiveReady.normalize(to)}
        end
    }
  end

  # Each requirement of `body` as its title and the text under its heading.
  defp blocks(body) do
    for block <- Regex.split(@block, body), [_, title] <- [Regex.run(@title, block)] do
      [_ | text] = String.split(block, "\n", parts: 2)
      {ArchiveReady.normalize(title), text |> Enum.join() |> String.trim()}
    end
  end

  defp titles(blocks), do: Enum.map(blocks, &elem(&1, 0))
end
