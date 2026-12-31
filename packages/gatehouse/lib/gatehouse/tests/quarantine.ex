defmodule Gatehouse.Tests.Quarantine do
  @moduledoc """
  A flipping test is quarantined with an owner and a date:
  `@tag quarantine: {"owner", ~D[2026-10-20]}` (also `@describetag` and
  `@moduletag`). The `:quarantine` tier excludes it from every blocking lane,
  `report/2` runs it in a lane that never fails, and `check/2` refuses a tag
  with no owner or date, one older than 14 days, a count over the app's
  `quarantine` row in its ceiling file (`tests: [suites:]`), and a tag on a
  test the push changed.
  """

  alias Gatehouse.Tests.{FlakeBudget, QuarantineLedger}

  @max_age_days 14
  @tag_line ~r/^(\s*)@(moduletag|describetag|tag)\s+(.*)$/
  @quarantine ~r/\bquarantine:\s*(\{[^}]*\}|[^\s,\]]+)/
  @owner_date ~r/\A\{\s*"([^"]+)"\s*,\s*~D\[(\d{4}-\d{2}-\d{2})\]\s*\}\z/
  @test_line ~r/^(\s*)test\s+"((?:[^"\\]|\\.)*)"/
  @describe_line ~r/^(\s*)describe\s+"/

  @type finding :: %{file: String.t() | nil, line: pos_integer() | nil, detail: String.t()}

  @doc "The tags a blocking lane excludes."
  @spec exclude() :: [atom()]
  def exclude, do: [:quarantine]

  @doc "The suites with a ceiling file under `root`, relative to it."
  @spec suites(Path.t()) :: [String.t()]
  def suites(root) do
    settings = Gatehouse.Tests.Settings.get(root)

    List.duplicate("*", settings.app_depth)
    |> Kernel.++([settings.suites])
    |> Path.join()
    |> Path.expand(root)
    |> Path.wildcard()
    |> Enum.map(&(&1 |> Path.dirname() |> Path.relative_to(root)))
    |> Enum.sort()
  end

  @doc """
  Each quarantine tag under `dir/test`: its file and line, its owner and date
  (`nil` when the tag lacks them) and the tests it covers.
  """
  @spec tags(Path.t()) :: [map()]
  def tags(dir) do
    dir
    |> Path.join("test/**/*_test.exs")
    |> Path.wildcard()
    |> Task.async_stream(&{&1, File.read!(&1)}, ordered: true, timeout: :infinity)
    |> Enum.flat_map(fn {:ok, {path, source}} ->
      if String.contains?(source, "quarantine"),
        do: file_tags(Path.relative_to(path, dir), source),
        else: []
    end)
  end

  defp file_tags(file, source) do
    lines = String.split(source, "\n")
    indexed = Enum.with_index(lines, 1)

    for {text, n} <- indexed,
        [_, _indent, kind, rest] <- [Regex.run(@tag_line, text)],
        [_, value] <- [Regex.run(@quarantine, rest)] do
      {owner, date} = owner_date(value)

      %{
        file: file,
        line: n,
        value: value,
        owner: owner,
        date: date,
        tests: covered(String.to_atom(kind), n, lines)
      }
    end
  end

  defp owner_date(value) do
    with [_, owner, text] <- Regex.run(@owner_date, value),
         {:ok, date} <- Date.from_iso8601(text) do
      {owner, date}
    else
      _ -> {nil, nil}
    end
  end

  defp covered(:tag, n, lines) do
    lines |> tests_from(n + 1) |> Enum.take(1)
  end

  defp covered(:moduletag, _n, lines), do: tests_from(lines, 1)

  defp covered(:describetag, n, lines) do
    upto = describe_end(lines, n)
    lines |> tests_from(n + 1) |> Enum.filter(&(&1.from < upto))
  end

  defp describe_end(lines, n) do
    start =
      lines
      |> Enum.with_index(1)
      |> Enum.take(n)
      |> Enum.reverse()
      |> Enum.find(fn {text, _} -> Regex.match?(@describe_line, text) end)

    case start do
      {text, from} ->
        [_, indent] = Regex.run(@describe_line, text)
        close = ~r/^#{indent}end\b/

        lines
        |> Enum.with_index(1)
        |> Enum.drop(from)
        |> Enum.find_value(length(lines) + 1, fn {line, i} -> Regex.match?(close, line) && i end)

      nil ->
        length(lines) + 1
    end
  end

  defp tests_from(lines, from) do
    indexed = Enum.with_index(lines, 1)

    for {text, n} <- indexed,
        n >= from,
        [_, indent, name] <- [Regex.run(@test_line, text)] do
      %{name: name, from: n, to: test_end(indexed, n, indent, text)}
    end
  end

  defp test_end(indexed, n, indent, text) do
    if Regex.match?(~r/,\s*do:/, text) do
      n
    else
      close = ~r/^#{indent}end\b/

      indexed
      |> Enum.drop(n)
      |> Enum.find_value(n, fn {line, i} -> Regex.match?(close, line) && i end)
    end
  end

  @doc "The number of quarantined tests under `dir/test`."
  @spec count(Path.t()) :: non_neg_integer()
  def count(dir), do: dir |> tags() |> counted()

  defp counted(tags) do
    tags
    |> Enum.flat_map(&Enum.map(&1.tests, fn t -> {&1.file, t.from} end))
    |> Enum.uniq()
    |> length()
  end

  @doc """
  Every finding for `dir`. Options: `today:` (a `Date`), `changed:` (`%{file => :all | MapSet of added lines}`,
  files relative to `dir`), `root:` (the checkout: refuses an owner its archive names
  and records each passing tag by `Gatehouse.Tests.QuarantineLedger`).
  """
  @spec check(Path.t(), keyword()) :: {:ok, []} | {:over, [finding()]}
  def check(dir, opts \\ []) do
    today = Keyword.get_lazy(opts, :today, &Date.utc_today/0)
    changed = Keyword.get(opts, :changed, %{})
    root = opts[:root]
    tags = tags(dir)
    per_tag = Enum.map(tags, &{&1, tag_findings(&1, today, changed, root)})
    findings = Enum.flat_map(per_tag, &elem(&1, 1)) ++ ceiling(dir, tags)
    if root, do: QuarantineLedger.record(root, dir, for({t, []} <- per_tag, do: t), @max_age_days)

    if findings == [], do: {:ok, []}, else: {:over, findings}
  end

  defp tag_findings(tag, today, changed, root) do
    names = names(tag)
    at = %{file: tag.file, line: tag.line}

    cond do
      is_nil(tag.owner) or is_nil(tag.date) ->
        [
          Map.put(
            at,
            :detail,
            "#{names}: the quarantine tag has no owner or no date; write " <>
              ~S|`quarantine: {"owner", ~D[YYYY-MM-DD]}`|
          )
        ]

      root && QuarantineLedger.archived?(root, tag.owner) ->
        [Map.put(at, :detail, "#{names}: " <> QuarantineLedger.archived_detail(tag.owner))]

      Date.diff(today, tag.date) > @max_age_days ->
        age = Date.diff(today, tag.date)

        [
          Map.put(
            at,
            :detail,
            "#{names}: quarantined #{age} days ago by #{tag.owner} (#{tag.date}), past the " <>
              "#{@max_age_days} days allowed; fix the test and remove the tag"
          )
        ]

      true ->
        changed_findings(tag, names, changed)
    end
  end

  defp changed_findings(tag, names, changed) do
    lines = Map.get(changed, tag.file)

    touched? =
      lines == :all or
        (lines != nil and
           Enum.any?(tag.tests, fn t ->
             Enum.any?(t.from..t.to, &(&1 != tag.line and MapSet.member?(lines, &1)))
           end))

    if touched?,
      do: [
        %{
          file: tag.file,
          line: tag.line,
          detail:
            "#{names}: the push changed this test and quarantines it; a quarantine cannot hide a regression introduced here"
        }
      ],
      else: []
  end

  defp names(%{tests: []} = tag), do: "#{tag.file}:#{tag.line} (no test follows the tag)"
  defp names(%{tests: tests}), do: Enum.map_join(tests, ", ", &~s|"#{&1.name}"|)

  defp ceiling(dir, tags) do
    count = counted(tags)
    row = Map.get(Gatehouse.Tests.SuiteChecks.ceilings(dir), "quarantine")

    if count > 0 and (row == nil or count > row) do
      named = tags |> Enum.flat_map(& &1.tests) |> Enum.map(& &1.name) |> Enum.uniq()

      [
        %{
          file: nil,
          line: nil,
          report: true,
          detail:
            "quarantine #{count} > #{row || "no row"} in #{Path.basename(dir)}/test.ceiling: " <>
              Enum.join(named, ", ")
        }
      ]
    else
      []
    end
  end

  @doc """
  The gate step: every suite under `root`, with the lines the working tree and the
  branch added against `base`, as `{failing, reported}`, each a list of
  `"suite/file:line detail"` strings; a count over the `quarantine` row is
  reported, or fails under `tests: [quarantine_ceiling: :fail]` (`testing/FR-12289`).
  """
  @spec main(Path.t(), keyword()) :: {[String.t()], [String.t()]}
  def main(root, opts \\ []) do
    changed = changed_lines(root, Keyword.get(opts, :base))
    reports? = Gatehouse.Tests.Settings.get(root).quarantine_ceiling == :report

    all =
      for suite <- suites(root),
          {:over, findings} <- [
            check(Path.join(root, suite), changed: Map.get(changed, suite, %{}), root: root)
          ],
          finding <- findings,
          do:
            {reports? and finding[:report] == true,
             "  " <> where(suite, finding) <> " " <> finding.detail}

    {flake_failing, flake_reported} =
      FlakeBudget.check(root, Keyword.take(opts, [:gate, :flake]) |> flake_opts())

    {for({false, line} <- all, do: line) ++ flake_failing,
     for({true, line} <- all, do: line) ++ flake_reported}
  end

  defp flake_opts(opts), do: Keyword.get(opts, :flake, []) ++ Keyword.take(opts, [:gate])

  defp where(suite, %{file: nil}), do: suite
  defp where(suite, %{file: file, line: nil}), do: "#{suite}/#{file}"
  defp where(suite, %{file: file, line: line}), do: "#{suite}/#{file}:#{line}"

  @doc "`%{suite => %{file => :all | MapSet}}` of the test lines added in the working tree and since `base`."
  @spec changed_lines(Path.t(), String.t() | nil) :: map()
  def changed_lines(root, base) do
    ranges = ["HEAD"] ++ if(base = base || merge_base(root), do: [base], else: [])

    for range <- ranges,
        {path, lines} <- diff(root, range),
        suite = Enum.find(suites(root), &String.starts_with?(path, &1 <> "/test/")),
        reduce: %{} do
      acc ->
        file = Path.relative_to(path, suite)

        update_in(
          acc,
          [Access.key(suite, %{}), Access.key(file, MapSet.new())],
          &MapSet.union(&1, lines)
        )
    end
  end

  defp merge_base(root) do
    case System.cmd("git", ["merge-base", Gatehouse.Base.ref(root), "HEAD"],
           cd: root,
           stderr_to_stdout: true
         ) do
      {out, 0} -> String.trim(out)
      _ -> nil
    end
  end

  defp diff(root, base) do
    args = ["diff", "--unified=0", "--no-color", "--no-ext-diff", base, "--", "*_test.exs"]

    case System.cmd("git", args, cd: root, stderr_to_stdout: true) do
      {out, 0} -> parse_diff(out)
      _ -> []
    end
  end

  defp parse_diff(text) do
    text
    |> String.split("\n")
    |> Enum.reduce({%{}, nil}, fn line, {acc, file} ->
      case {line, Regex.run(~r/^@@ -\S+ \+(\d+)(?:,(\d+))? @@/, line)} do
        {"+++ b/" <> path, _} ->
          {Map.put_new(acc, path, MapSet.new()), path}

        {_, [_, start | count]} when file != nil ->
          start = String.to_integer(start)
          count = String.to_integer(List.first(count, "1"))

          {Map.update!(acc, file, &MapSet.union(&1, MapSet.new(start..(start + count - 1)//1))),
           file}

        _ ->
          {acc, file}
      end
    end)
    |> elem(0)
    |> Enum.to_list()
  end

  @doc """
  The report-only lane: runs each suite's quarantined tests and prints each one with its owner,
  date and outcome; `:ok`, or `{:warned, names}` when a test failed. Options: `args:` and `env:`
  (functions of the suite); `root:` (the checkout: records each outcome and prints the ledger
  line of `Gatehouse.Tests.QuarantineLedger.runs/5`) and `today:`.
  """
  @spec report([Path.t()], keyword()) :: :ok | {:warned, String.t()}
  def report(dirs, opts \\ []) do
    dirs
    |> Enum.flat_map(&report_suite(&1, opts))
    |> Gatehouse.Gates.reported()
  end

  defp report_suite(dir, opts) do
    case tags(dir) do
      [] -> []
      tags -> report_tags(dir, tags, opts)
    end
  end

  defp report_tags(dir, tags, opts) do
    {output, status} = run(dir, opts)
    failed = failed_tests(output)
    IO.puts("quarantine: #{dir}, #{count(dir)} test(s), exit #{status}")

    runs = for tag <- tags, test <- tag.tests, do: {tag, test, outcome(failed, test)}
    today = opts[:today] || Date.utc_today()
    Enum.each(QuarantineLedger.runs(opts[:root], dir, runs, today, @max_age_days), &IO.puts/1)

    if failed != [], do: IO.puts(output)
    failed
  end

  defp outcome(failed, test),
    do: if(Enum.any?(failed, &String.ends_with?(&1, test.name)), do: "failed", else: "passed")

  defp run(dir, opts) do
    args = ["test", "--only", "quarantine" | arg(opts, :args, dir, [])]
    env = arg(opts, :env, dir, [{"MIX_ENV", "test"}])
    System.cmd("mix", args, cd: dir, env: env, stderr_to_stdout: true)
  end

  defp arg(opts, key, dir, default) do
    case opts[key] do
      nil -> default
      fun -> fun.(dir)
    end
  end

  defp failed_tests(output) do
    for [_, name] <- Regex.scan(~r/^\s+\d+\) test (.*) \([\w.]+\)\s*$/m, output), do: name
  end
end
