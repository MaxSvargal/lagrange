defmodule Gatehouse.Bookkeeping.Debt do
  @moduledoc """
  The `ratchets:` table of the `bookkeeping:` section held to its rows
  (`testing/FR-929`, `testing/FR-930`): each tracked ratchet file has an
  entry naming its owner, a limit entry names `band: {pct, floor}`
  (`verification/FR-1090`), `headroom:` (a count) or `ratchet: :down`,
  and each row of a `debt: true` file names an owner and an end date. A
  row past its date or without either fails. A project with no
  `ratchets:` table is not checked. Each ending of `Gatehouse.Endings` is a
  finding that does not block (`verification/FR-9153`), as is each group of
  rows ending within `warn_days:` (`testing/FR-1070`) and each end date more
  than `cliff:` rows share across the debt files (`testing/FR-1071`). "Today" is
  `Gatehouse.Warns.today/1` (`verification/FR-9154`).
  """

  @behaviour Gatehouse.Check

  alias Gatehouse.{Bookkeeping, Endings, Finding}
  alias Gatehouse.Bookkeeping.Forced

  @impl true
  def blocking?, do: false

  @impl true
  def findings(root), do: findings(root, Gatehouse.Warns.today())

  @doc false
  @spec findings(Path.t(), Date.t(), keyword()) :: [Finding.t()]
  def findings(root, today, opts \\ []) do
    settings = Bookkeeping.settings(root)

    rows =
      if settings.ratchet_table do
        for path <- tracked(root, settings),
            finding <- file(root, path, Bookkeeping.ratchet(path, settings), settings, today),
            do: finding
      else
        []
      end

    notices = Endings.near(root, today, opts)
    groups = if settings.ratchet_table, do: Endings.groups(root, settings), else: []

    rows ++
      for(ending <- notices, do: notice(ending.file, Endings.text(ending))) ++
      warnings(groups, MapSet.new(notices, & &1.key), today, settings.warn_days) ++
      cliffs(groups, today, settings.cliff)
  end

  defp notice(file, message), do: %Finding{rule: "debt", file: file, message: message}

  defp warnings(groups, named, today, days) do
    for group <- Enum.sort_by(groups, &{Date.to_iso8601(&1.until), &1.file, &1.owner}),
        left = Date.diff(group.until, today),
        days > 0 and left in 0..days//1,
        not MapSet.member?(named, group.key) do
      notice(
        group.file,
        "#{group.item}: ends on #{group.until}, #{left(left)} (owner #{group.owner}); " <>
          "pay before then, or move the date in a commit (testing/FR-1070)"
      )
    end
  end

  defp left(0), do: "today"
  defp left(1), do: "in 1 day"
  defp left(days), do: "in #{days} days"

  defp cliffs(groups, today, cliff) do
    for {until, dated} <- groups |> Enum.group_by(& &1.until) |> Enum.sort_by(&elem(&1, 0), Date),
        not Date.before?(until, today),
        count = dated |> Enum.map(& &1.rows) |> Enum.sum(),
        count > cliff do
      files =
        dated
        |> Enum.group_by(& &1.file, & &1.rows)
        |> Enum.sort()
        |> Enum.map_join(", ", fn {file, rows} -> "#{file} #{Enum.sum(rows)}" end)

      notice(
        nil,
        "#{count} debt rows end on #{until}, over the cliff of #{cliff} (#{files}): " <>
          "move some to a date with fewer (testing/FR-1071)"
      )
    end
  end

  defp entry_problems(options) do
    headroom = options[:headroom]
    band = options[:band]

    [
      not is_binary(options[:owner]) && "names no `owner:`",
      (options[:debt] != true and headroom == nil and band == nil and options[:ratchet] != :down) &&
        "is a limit with neither `band:`, `headroom:` nor `ratchet: :down`",
      (headroom != nil and not count?(headroom)) && "has a `headroom:` that is not a count",
      (band != nil and not match?({pct, floor} when is_integer(pct) and is_integer(floor), band)) &&
        "has a `band:` that is not `{percent, floor}`",
      (match?({_, _}, band) and not (count?(elem(band, 0)) and count?(elem(band, 1)))) &&
        "has a `band:` with a negative part"
    ]
    |> Enum.filter(& &1)
  end

  defp count?(n), do: is_integer(n) and n >= 0

  defp file(_root, path, nil, _settings, _today) do
    [blocking(path, nil, "no `bookkeeping: [ratchets:]` entry names its owner and kind")]
  end

  defp file(root, path, options, settings, today) do
    problems =
      for problem <- entry_problems(options), do: blocking(path, nil, "its entry #{problem}")

    problems ++ if(options[:debt], do: rows(root, path, settings, today), else: [])
  end

  defp rows(root, path, settings, today) do
    kind = Bookkeeping.kind(path, settings) || :register

    case File.read(Path.join(root, path)) do
      {:ok, text} ->
        for {n, row} <- Bookkeeping.numbered(kind, text),
            message <- row(root, row, today),
            do: blocking(path, n, message)

      {:error, _} ->
        []
    end
  end

  defp row(root, %{key: key, owner: owner, forced: section}, _today) when is_binary(section) do
    name = "`#{key}`"

    cond do
      owner == nil ->
        [
          "forced row #{name} names no owner: end it with `# owner: <handle or change> forced: #{section}`"
        ]

      Forced.forced?(root, key, section) ->
        []

      true ->
        [
          "forced row #{name} of #{owner}: the edge is no longer forced by `#{section}`: pay the row"
        ]
    end
  end

  defp row(_root, %{key: key, owner: owner, until: until}, today) do
    name = "`#{key}`"

    case {owner, until && Date.from_iso8601(until)} do
      {owner, date} when owner == nil or date == nil ->
        [
          "debt row #{name} names no #{missing(owner, until)}: end it with `# owner: <handle or change> until: <date>`"
        ]

      {owner, {:error, _}} ->
        ["debt row #{name} of #{owner} ends on `#{until}`, which is not a date"]

      {owner, {:ok, date}} ->
        if Date.before?(date, today),
          do: [
            "debt row #{name} of #{owner} ended on #{until}: pay it, or move the date in a commit"
          ],
          else: []
    end
  end

  defp missing(nil, nil), do: "owner and no end date"
  defp missing(nil, _), do: "owner"
  defp missing(_, nil), do: "end date"

  defp blocking(path, line, message),
    do: %Finding{rule: "debt", file: path, line: line, message: message, blocking: true}

  # Each git-tracked file the `kinds:` or `ratchets:` globs select.
  @doc false
  @spec tracked(Path.t(), Bookkeeping.settings()) :: [String.t()]
  def tracked(root, settings) do
    globs = settings.globs ++ Enum.flat_map(settings.ratchets, &elem(&1, 1))
    specs = globs |> Enum.uniq() |> Enum.map(&(":(glob)" <> &1))

    case System.cmd("git", ["ls-files", "-z", "--" | specs], cd: root, stderr_to_stdout: true) do
      {listing, 0} -> listing |> String.split(<<0>>, trim: true) |> Enum.sort()
      _ -> []
    end
  end
end
