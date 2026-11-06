defmodule Gatehouse.Bookkeeping.DebtInit do
  @moduledoc """
  Writes `owner:` and `until:` on each debt row that lacks them
  (`testing/FR-929`, design D4). The owner is the row's change, or else
  the author of the commit that brought the row; the end date is that
  commit's day plus 90 days, and no sooner than 30 days from today. Limit
  rows and rows that already name both stay as they are.
  """

  alias Gatehouse.Bookkeeping
  alias Gatehouse.Bookkeeping.Debt

  @doc false
  @spec write(Path.t(), Date.t()) :: [String.t()]
  def write(root, today \\ Date.utc_today()) do
    settings = Bookkeeping.settings(root)

    for path <- Debt.tracked(root, settings),
        Bookkeeping.ratchet(path, settings)[:debt] == true,
        written?(root, path, Bookkeeping.kind(path, settings) || :register, today),
        do: path
  end

  defp written?(root, path, kind, today) do
    file = Path.join(root, path)
    text = File.read!(file)

    open =
      for {n, row} <- Bookkeeping.numbered(kind, text),
          row.owner == nil or row.until == nil,
          do: {n, row}

    if open == [] do
      false
    else
      landed = blame(root, path)
      lines = text |> String.split("\n") |> List.to_tuple()

      lines =
        Enum.reduce(open, lines, fn {n, row}, lines ->
          put_elem(lines, n - 1, annotate(row, Map.fetch!(landed, n), today))
        end)

      File.write!(file, lines |> Tuple.to_list() |> Enum.join("\n"))
      true
    end
  end

  defp annotate(row, {handle, day}, today) do
    until = Enum.max([Date.add(day, 90), Date.add(today, 30)], Date)

    notes =
      [
        row.owner == nil && "owner: #{row.change || handle}",
        row.until == nil && "until: #{until}"
      ]
      |> Enum.filter(& &1)
      |> Enum.join(" ")

    line = String.trim_trailing(row.line)
    if row.change || row.owner || row.until, do: "#{line} #{notes}", else: "#{line}  # #{notes}"
  end

  # Each line number of `path` with the handle and day of the commit that brought it.
  defp blame(root, path) do
    {out, 0} = System.cmd("git", ["blame", "--line-porcelain", "--", path], cd: root)

    out
    |> String.split("\n")
    |> Enum.reduce({%{}, nil}, fn line, {acc, at} ->
      case String.split(line, " ") do
        [sha, _orig, final | _] when byte_size(sha) == 40 ->
          {acc, %{line: String.to_integer(final), uncommitted: sha =~ ~r/\A0+\z/}}

        ["author-mail", mail] ->
          {acc, Map.put(at, :mail, mail)}

        ["author-time", time] ->
          {acc,
           Map.put(
             at,
             :day,
             time |> String.to_integer() |> DateTime.from_unix!() |> DateTime.to_date()
           )}

        _ when binary_part(line, 0, min(byte_size(line), 1)) == "\t" ->
          {Map.put(acc, at.line, {handle(root, at), at.day}), at}

        _ ->
          {acc, at}
      end
    end)
    |> elem(0)
  end

  defp handle(root, %{uncommitted: true}) do
    case System.cmd("git", ["config", "user.email"], cd: root) do
      {mail, 0} -> handle_of(String.trim(mail))
      _ -> "@unowned"
    end
  end

  defp handle(_root, %{mail: mail}), do: handle_of(mail)

  defp handle_of(mail), do: "@" <> (mail |> String.trim_leading("<") |> String.split("@") |> hd())
end
