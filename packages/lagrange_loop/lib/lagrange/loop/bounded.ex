defmodule Lagrange.Loop.Bounded do
  @moduledoc """
  The one bound on what a loop command puts into a client's context
  (`coding-loop/FR-12244`): `rows/3` fits groups of rows into a budget,
  each with the count of what it leaves out, and `text/3` does so for a
  whole output of titled sections or of JSON.
  """
  @moduledoc tier: :internal

  @bytes 16_384
  @row 240
  @named 40
  @title 120

  @typedoc """
  Rows under one count: `more` is what follows `+N more` when rows are left
  out, `heading` a line printed before them, and `ends: :both` keeps rows
  from both ends instead of the first ones, `most` caps the rows shown, and
  `names` holds one name per row, printed for the rows left out.
  """
  @type group :: %{
          required(:rows) => [String.t()],
          required(:more) => String.t(),
          optional(:heading) => String.t(),
          optional(:ends) => :first | :both,
          optional(:most) => pos_integer(),
          optional(:names) => [String.t()]
        }

  @doc "The bound in bytes."
  @spec bytes() :: pos_integer()
  def bytes, do: @bytes

  @doc """
  The lines of `groups` within `budget` bytes, each line counted with a
  newline and an indent of two. Rows are taken one per group in turn, so an
  early group is served first and none starves the others; a row is cut to
  one line, a group with hidden rows ends in `+N more`, and one with only cut
  rows in `whole` and the same command. Groups
  whose counts alone do not fit are folded into one last count naming `rest`.
  """
  @spec rows([group()], integer(), String.t()) :: [String.t()]
  def rows(groups, budget, rest) do
    groups = Enum.reject(groups, &(&1.rows == []))
    {groups, folded, left} = fold(groups, budget, rest)
    width = max(@row, div(max(left, 0), max(Enum.sum_by(groups, &shown/1), 1)) - 3)

    groups
    |> Enum.map(&%{group: &1, queue: queue(&1, width), taken: 0})
    |> take(left, [])
    |> Enum.flat_map(&print(&1, width))
    |> Kernel.++(folded)
  end

  # The groups whose heading and count fit, the line that counts the others,
  # and what is left for rows.
  defp fold(groups, budget, rest) do
    fits =
      groups
      |> Enum.scan(0, &(&2 + frame(&1)))
      |> Enum.take_while(&(&1 <= budget))

    if length(fits) == length(groups) do
      {groups, [], budget - (List.last(fits) || 0)}
    else
      room = budget - cost(folded(groups, rest))
      keep = Enum.count(fits, &(&1 <= room))
      {kept, others} = Enum.split(groups, keep)
      {kept, [folded(others, rest)], room - if(keep == 0, do: 0, else: Enum.at(fits, keep - 1))}
    end
  end

  defp folded(groups, rest),
    do: "+#{Enum.sum_by(groups, &length(&1.rows))} more in #{length(groups)} groups: #{rest}"

  defp frame(group) do
    cost(more(group, length(group.rows))) +
      if(heading = group[:heading], do: cost(heading), else: 0)
  end

  defp shown(group), do: min(length(group.rows), group[:most] || length(group.rows))

  defp more(group, n) do
    names =
      if names = group[:names], do: "; #{names |> Enum.take(-n) |> Enum.join(" ")}", else: ""

    "+#{n} more#{group.more}#{names}"
  end

  defp cost(line), do: byte_size(line) + 3

  defp queue(group, width) do
    costs = Enum.map(group.rows, &cost(shorten(&1, width)))

    costs =
      if group[:ends] == :both,
        do: alternate(costs, Enum.reverse(costs), length(costs)),
        else: costs

    Enum.take(costs, shown(group))
  end

  defp alternate(_, _, 0), do: []
  defp alternate([first | rest], other, n), do: [first | alternate(other, rest, n - 1)]

  # One row of each open group per round; a group whose next row does not
  # fit is done.
  defp take([], _left, done), do: Enum.sort_by(done, & &1.place)

  defp take(open, left, done) do
    open = open |> Enum.with_index() |> Enum.map(fn {g, i} -> Map.put_new(g, :place, i) end)

    {open, {left, done}} =
      Enum.flat_map_reduce(open, {left, done}, fn
        %{queue: [cost | queue]} = g, {left, done} when cost <= left ->
          {[%{g | queue: queue, taken: g.taken + 1}], {left - cost, done}}

        g, {left, done} ->
          {[], {left, [g | done]}}
      end)

    take(open, left, done)
  end

  defp print(%{group: group, taken: taken}, width) do
    hidden = length(group.rows) - taken
    first = if group[:ends] == :both, do: div(taken + 1, 2), else: taken
    {head, tail} = Enum.split(group.rows, first)

    List.wrap(group[:heading]) ++
      Enum.map(head, &shorten(&1, width)) ++
      if(hidden > 0, do: [more(group, hidden)], else: []) ++
      (tail |> Enum.drop(hidden) |> Enum.map(&shorten(&1, width))) ++
      if(hidden == 0 and group.more != "", do: whole(group, width), else: [])
  end

  defp whole(group, width),
    do: if(Enum.any?(group.rows, &(byte_size(&1) > width)), do: ["whole#{group.more}"], else: [])

  @doc "`row` as one line of at most `width` bytes, a cut marked by `...`."
  @spec shorten(String.t(), pos_integer()) :: String.t()
  def shorten(row, width) do
    row = String.replace(row, ~r/\s*\n\s*/, " ")

    if byte_size(row) <= width,
      do: row,
      else: (row |> binary_part(0, width - 3) |> String.replace_invalid("")) <> "..."
  end

  @doc """
  `text` as it is within the bound. Over it, a first line with its size and
  `whole`, the shell command that prints it all, then the titled sections of
  `sections/1` with their counts and rows from both ends; a JSON text stays
  JSON, its left out members counted under `bounded`. `section:` gives the
  command that prints the section of a name in full.
  """
  @spec text(String.t(), String.t(), keyword()) :: String.t()
  def text(text, whole, opts \\ [])
  def text(text, _whole, _opts) when byte_size(text) <= @bytes, do: text

  def text(text, whole, opts) do
    whole = shorten(whole, 1_000)

    case JSON.decode(text) do
      {:ok, value} when is_map(value) or is_list(value) -> json(value, byte_size(text), whole)
      _ -> plain(text, whole, opts)
    end
  end

  defp plain(text, whole, opts) do
    first = "cut to #{@bytes} of #{byte_size(text)} bytes; the whole, in a shell: #{whole}"
    sections = sections(text)

    groups =
      for {title, rows} <- sections do
        more = if command = opts[:section], do: ": " <> command.(name(title)), else: ""
        group = %{rows: rows, more: more, ends: :both}

        if match?([{"head", _}], sections),
          do: group,
          else: Map.put(group, :heading, "#{shorten(title, @title)}: [#{length(rows)} lines]")
      end

    Enum.map_join([first | rows(groups, @bytes - cost(first), whole)], "", &(&1 <> "\n"))
  end

  @doc """
  The sections of an output, `{title, rows}` in order: a title is a line at
  the margin that ends in `:`, its rows the lines up to the next blank one;
  lines under no title are the rows of `head`.
  """
  @spec sections(String.t()) :: [{String.t(), [String.t()]}]
  def sections(text) do
    {titled, loose, _open} =
      text
      |> String.split("\n")
      |> Enum.reduce({[], [], false}, fn line, {titled, loose, open} ->
        cond do
          String.trim(line) == "" ->
            {titled, loose, false}

          title?(line) ->
            {[{String.trim_trailing(line, ":"), []} | titled], loose, true}

          open ->
            [{title, rows} | others] = titled
            {[{title, [line | rows]} | others], loose, true}

          true ->
            {titled, [line | loose], false}
        end
      end)

    head = if loose == [], do: [], else: [{"head", Enum.reverse(loose)}]
    head ++ (titled |> Enum.reverse() |> Enum.map(fn {t, rows} -> {t, Enum.reverse(rows)} end))
  end

  defp title?(line), do: line =~ ~r/^[^\s\-].*:$/

  @doc "The name a section is asked by: its title up to a parenthesis."
  @spec name(String.t()) :: String.t()
  def name(title), do: title |> String.split(" (") |> hd()

  defp json(value, size, whole) do
    note = %{"bytes" => size, "limit" => @bytes, "whole" => whole}
    room = @bytes - 200 - byte_size(JSON.encode!(whole))
    out = members(value, note, room)
    if byte_size(out) <= @bytes, do: out, else: JSON.encode!(%{"bounded" => note})
  end

  defp members(rows, note, room) when is_list(rows) do
    kept = fitting(rows, room, &byte_size(JSON.encode!(&1)))
    cut = length(rows) - length(kept)
    JSON.encode!(%{"bounded" => Map.put(note, "cut", cut), "rows" => kept})
  end

  # The smallest members first; the names of the cut ones share the bound.
  defp members(members, note, room) do
    sized =
      members
      |> Enum.map(fn {key, value} -> {byte_size(JSON.encode!(%{key => value})), key, value} end)
      |> Enum.sort()

    kept = fitting(sized, div(room, 2), &elem(&1, 0))
    cut = Enum.drop(sized, length(kept))

    named =
      cut
      |> Enum.take(@named)
      |> Map.new(fn {bytes, key, value} ->
        {shorten(key, 60), %{"bytes" => bytes, "count" => count(value)}}
      end)

    note = Map.merge(note, %{"cut" => length(cut), "members" => named})

    kept
    |> Map.new(fn {_, key, value} -> {key, value} end)
    |> Map.put("bounded", note)
    |> JSON.encode!()
  end

  defp fitting(rows, room, size) do
    rows
    |> Enum.scan({nil, 0}, fn row, {_, sum} -> {row, sum + size.(row) + 1} end)
    |> Enum.take_while(fn {_, sum} -> sum <= room end)
    |> Enum.map(&elem(&1, 0))
  end

  defp count(value) when is_map(value), do: map_size(value)
  defp count(value) when is_list(value), do: length(value)
  defp count(_value), do: 1
end
