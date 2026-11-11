defmodule Gatehouse.Review.Benchmark do
  @moduledoc """
  The review measured against known defects (`verification/FR-909`). A
  corpus row names a fix commit and the lines a reviewer should flag, or a
  clean commit. A defect is replayed as the fix commit with its non-test
  changes reversed, reviewed against the fix; a clean commit is reviewed
  against its parent. A source catches a defect when one of its findings
  lands in a flagged line's clause, and each of its findings on a clean
  commit is a false alarm. A defect a source caught in the baseline and no
  longer catches is reported `warned`.

  `opts` of `run/3`: `prepare:` `fn root, row -> {:ok, dir, base, cleanup} |
  {:error, reason}` and `review:` `fn dir, base -> report` stand in for the
  scratch clone and `Gatehouse.Review.run/2`.
  """
  @moduledoc tier: :internal

  alias Gatehouse.Mutation.Scope

  @header "kind\tcommit\tfile\tlines\twhat a reviewer should flag"

  @spec read(Path.t()) :: [map()]
  def read(path) do
    path
    |> File.read!()
    |> String.split("\n", trim: true)
    |> Enum.reject(&(&1 == @header))
    |> Enum.map(fn line ->
      [kind, commit, file, lines | _] = String.split(line, "\t") ++ ["", ""]
      %{kind: String.to_existing_atom(kind), commit: commit, file: file, lines: ranges(lines)}
    end)
  end

  defp ranges(text) do
    for part <- String.split(text, ",", trim: true) do
      case String.split(part, "-") do
        [a] -> String.to_integer(a)..String.to_integer(a)
        [a, b] -> String.to_integer(a)..String.to_integer(b)
      end
    end
  end

  @doc "Reviews each commit of the corpus once; each row gets its report or the reason it has none."
  @spec run(Path.t(), [map()], keyword()) :: [map()]
  def run(root, rows, opts \\ []) do
    prepare = opts[:prepare] || (&prepare/2)
    review = opts[:review] || fn dir, base -> Gatehouse.Review.run(dir, base: base) end

    rows
    |> Enum.group_by(&{&1.kind, &1.commit})
    |> Enum.flat_map(fn {_, [first | _] = group} ->
      case prepare.(root, first) do
        {:ok, dir, base, cleanup} ->
          try do
            report = review.(dir, base)
            Enum.map(group, &score(&1, report, dir))
          after
            cleanup.()
          end

        {:error, reason} ->
          Enum.map(group, &Map.merge(&1, %{error: reason, caught: [], alarms: %{}}))
      end
    end)
  end

  defp score(%{kind: :clean} = row, report, _dir),
    do: Map.merge(row, %{caught: [], alarms: Enum.frequencies_by(report.findings, & &1.source)})

  defp score(%{kind: :defect} = row, report, dir) do
    clauses = widen(row, dir)

    caught =
      for f <- report.findings,
          f.file == row.file,
          Enum.any?(clauses, &(f.line in &1)),
          uniq: true,
          do: f.source

    Map.merge(row, %{caught: caught, alarms: %{}})
  end

  defp widen(row, dir) do
    clauses =
      case File.read(Path.join(dir, row.file)) do
        {:ok, source} -> Scope.clauses_in(source, row.file)
        _ -> []
      end

    for range <- row.lines do
      Enum.reduce(clauses, range, fn c, acc ->
        if Range.disjoint?(c.first..c.last, range),
          do: acc,
          else: min(acc.first, c.first)..max(acc.last, c.last)
      end)
    end
  end

  @doc "`[{source, commit, file}]` for each defect a source caught."
  @spec catches([map()]) :: [{String.t(), String.t(), String.t()}]
  def catches(results) do
    for %{kind: :defect} = r <- results, source <- r.caught, uniq: true do
      {Atom.to_string(source), r.commit, r.file}
    end
    |> Enum.sort()
  end

  @spec read_baseline(Path.t()) :: [{String.t(), String.t(), String.t()}]
  def read_baseline(path) do
    case File.read(path) do
      {:ok, body} ->
        for line <- String.split(body, "\n", trim: true),
            [source, commit, file] <- [String.split(line, "\t")],
            source != "source",
            do: {source, commit, file}

      _ ->
        []
    end
  end

  @spec baseline([map()]) :: String.t()
  def baseline(results),
    do:
      Enum.map_join(
        [{"source", "commit", "file"} | catches(results)],
        &(Tuple.to_list(&1) |> Enum.join("\t") |> Kernel.<>("\n"))
      )

  @doc "Each baseline catch the results no longer have."
  @spec lost([map()], [{String.t(), String.t(), String.t()}]) :: [tuple()]
  def lost(results, baseline), do: baseline -- catches(results)

  @doc "The counts per source in Markdown, then `warned` with each lost catch, or `ok`."
  @spec report([map()], [tuple()]) :: String.t()
  def report(results, baseline) do
    defects = Enum.count(results, &(&1.kind == :defect))
    cleans = results |> Enum.filter(&(&1.kind == :clean)) |> Enum.uniq_by(& &1.commit) |> length()
    caught = catches(results)

    sources =
      Enum.uniq(
        Enum.map(caught, &elem(&1, 0)) ++
          for(r <- results, {s, _} <- r.alarms, do: Atom.to_string(s)) ++
          Enum.map(baseline, &elem(&1, 0))
      )

    alarms =
      results
      |> Enum.filter(&(&1.kind == :clean))
      |> Enum.uniq_by(& &1.commit)
      |> Enum.flat_map(&Map.to_list(&1.alarms))

    rows =
      Enum.map_join(Enum.sort(sources), fn s ->
        n = Enum.count(caught, &(elem(&1, 0) == s))
        a = for({src, k} <- alarms, Atom.to_string(src) == s, do: k) |> Enum.sum()
        "| #{s} | #{n} of #{defects} | #{a} on #{cleans} clean |\n"
      end)

    errors =
      for %{error: reason} = r <- results,
          do: "Not reviewed: #{short(r.commit)} #{r.file}: #{reason}\n"

    verdict =
      case lost(results, baseline) do
        [] ->
          "ok: no source misses a defect the baseline caught.\n"

        lost ->
          "warned: a source misses a defect the baseline caught.\n" <>
            Enum.map_join(lost, fn {s, c, f} -> "- #{s} no longer catches #{short(c)} #{f}\n" end)
      end

    "Benchmark over #{defects} defect(s) and #{cleans} clean commit(s).\n\n" <>
      "| source | caught | false alarms |\n| --- | --- | --- |\n" <>
      rows <> "\n" <> Enum.join(errors) <> verdict
  end

  defp short(commit), do: String.slice(commit, 0, 9)

  @doc false
  def prepare(root, row) do
    dir = Path.join(System.tmp_dir!(), "gatehouse-bench-#{System.unique_integer([:positive])}")
    cleanup = fn -> File.rm_rf!(dir) end

    with :ok <- git(root, ["clone", "-q", "--shared", "--no-checkout", root, dir]),
         :ok <- git(dir, ["checkout", "-q", "--detach", row.commit]),
         {:ok, base} <- replay(dir, row) do
      {:ok, dir, base, cleanup}
    else
      {:error, reason} ->
        cleanup.()
        {:error, reason}
    end
  end

  defp replay(_dir, %{kind: :clean, commit: commit}), do: {:ok, commit <> "^"}

  defp replay(dir, %{kind: :defect, commit: commit}) do
    {names, 0} = System.cmd("git", ["diff", "--name-only", commit <> "^", commit], cd: dir)

    code =
      names
      |> String.split("\n", trim: true)
      |> Enum.reject(&(String.contains?(&1, "/test/") or String.ends_with?(&1, "_test.exs")))

    patch = Path.join(dir, ".git/gatehouse-bench.patch")

    {diff, 0} =
      System.cmd("git", ["diff", "--binary", commit <> "^", commit, "--" | code], cd: dir)

    File.write!(patch, diff)

    with :ok <- git(dir, ["apply", "-R", patch]), do: {:ok, commit}
  end

  defp git(dir, args) do
    case System.cmd("git", args, cd: dir, stderr_to_stdout: true) do
      {_, 0} -> :ok
      {out, _} -> {:error, "git #{hd(args)}: #{String.trim(out)}"}
    end
  end
end
