defmodule Mix.Tasks.Gatehouse.Reach do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Prints what the node closure of each test reaches"
  @moduledoc """
  Prints figures of the node closure (`testing/FR-1296`) over the test files
  not tagged `closure: :tree`.

      mix gatehouse.reach --compare   # each test and file in a node closure, not in the module closure
      mix gatehouse.reach --stats     # p10, p50, p90 and max of the own reach and the full closure
      mix gatehouse.reach --stats --base REF  # non-zero when a package selects over 5 % more than at REF
      mix gatehouse.reach --unresolved  # each place that lists modules or evaluates a text
      mix gatehouse.reach --against-runs [--write]  # each module a test ran and its closure lacks

  `--compare` prints the pairs the node graph adds over the files the module
  graph scans, then counts the pairs that pass through a file the module
  graph does not scan (a file evaluated as code is a leaf there) and names
  each such file. `--unresolved` prints the places no link can follow
  (`testing/FR-12205`); `--stats` ends with their number and the number of
  files with no compiler record. Before them it prints, for each package, the
  mean and the median number of tests a changed library file selects.
  `--base REF` runs the same at `REF`, in a checkout with that commit's own
  rules, and compares the means (`testing/FR-12207`); a `REF` from
  before `--stats` printed these means is refused.

  `--against-runs` holds each closure against the coverage record
  (`testing/FR-12206`): it runs a test file with a module its closure lacks
  alone and prints as missing each one that runs again. `--write` adds them to
  the `tests: [recorded_links:]` file, whose rows the graph holds as links. A
  row another source gives is printed as one to delete. With no coverage
  record it says so.
  """
  use Mix.Task

  alias Gatehouse.CodeLinks.Runs
  alias Gatehouse.Config
  alias Gatehouse.TempPath
  alias Gatehouse.Tests.Affected
  alias Gatehouse.Tests.Closure
  alias Gatehouse.Tests.Coverage
  alias Gatehouse.Tests.ReachReport
  alias Gatehouse.Tests.Store
  alias Gatehouse.Worktrees.Add

  @switches [
    compare: :boolean,
    stats: :boolean,
    unresolved: :boolean,
    base: :string,
    against_runs: :boolean,
    write: :boolean
  ]
  @usage "usage: mix gatehouse.reach --compare | --stats [--base REF] | --unresolved | " <>
           "--against-runs [--write]"

  @impl Mix.Task
  def run(args) do
    {opts, rest} = OptionParser.parse!(args, strict: @switches)

    if (rest != [] or (opts[:base] && !opts[:stats])) || (opts[:write] && !opts[:against_runs]),
      do: Mix.raise(@usage)

    root = Config.root()
    base = opts[:base] && at(root, opts[:base])
    cache = Affected.cache(Store.default(root))
    nodes = Closure.build(root, mode: :node, cache: cache)

    cond do
      opts[:compare] ->
        report = ReachReport.compare(nodes, Closure.build(root, mode: :module, cache: cache))
        for {test, file} <- report.pairs, do: Mix.shell().info("#{test}  #{file}")
        Mix.shell().info("gatehouse.reach: #{length(report.pairs)} pair(s)")

        if report.through > 0 do
          Mix.shell().info(
            "gatehouse.reach: #{report.through} more pair(s) through files " <>
              "the module closure does not scan (tests crossing each):"
          )

          for {file, n} <- report.files, do: Mix.shell().info("  #{n}  #{file}")
        end

      opts[:stats] ->
        selected = ReachReport.selected(nodes)

        for line <-
              ReachReport.stats(nodes) ++
                ReachReport.selected_lines(selected) ++
                [
                  "files with no compiler record: #{MapSet.size(nodes.links.unrecorded)}",
                  "unresolved places: #{length(nodes.links.unresolved)}"
                ],
            do: Mix.shell().info(line)

        if base, do: compare(base, selected, opts[:base])

      opts[:unresolved] ->
        for line <- nodes.links.unresolved, do: Mix.shell().info(line)

      opts[:against_runs] ->
        against_runs(root, nodes, opts[:write])

      true ->
        Mix.raise(@usage)
    end
  end

  defp against_runs(root, nodes, write?) do
    case Coverage.read(root) do
      {:ok, %{tests: ran}} ->
        found = Runs.compare(nodes, ran, &Runs.alone(root, &1, &2))
        if write?, do: Runs.add(root, found.missing)

        lines =
          for({test, why} <- found.failed, do: "not run  #{test}: #{why}") ++
            for({test, module} <- found.missing, do: "missing  #{test}  #{module}") ++
            for({test, module} <- found.given, do: "to delete  #{test}  #{module}") ++
            [
              "gatehouse.reach: #{length(found.missing)} missing link(s), " <>
                "#{length(found.given)} to delete"
            ]

        for line <- lines, do: Mix.shell().info(line)

      {:error, why} ->
        Mix.shell().info("gatehouse.reach: #{why}")
    end
  end

  # The figures of `ref`, by its own rules, from a checkout with this one's dependencies and builds.
  defp at(root, ref) do
    TempPath.with_path("reach-base", fn dir ->
      git!(root, ["worktree", "add", "-q", "--detach", dir, ref])

      try do
        for rel <- ["deps", "_build/#{Mix.env()}"],
            from = Path.join(root, rel),
            File.dir?(from),
            do: :ok = Gatehouse.Tree.clone(from, Path.join(dir, rel))

        {out, status} =
          System.cmd(Config.override(:mix) || "mix", ["gatehouse.reach", "--stats"],
            cd: dir,
            env: Enum.map(Add.unset(), &{&1, nil}),
            stderr_to_stdout: true
          )

        base = ReachReport.read(out)

        if status != 0 or base == %{},
          do:
            Mix.raise("gatehouse.reach: #{ref} prints no tests per changed library file:\n#{out}")

        for [line] <- Regex.scan(~r/^files with no compiler record: \d+$/m, out),
            do: Mix.shell().info("at the base, " <> line)

        base
      after
        git!(root, ["worktree", "remove", "--force", dir])
      end
    end)
  end

  defp git!(root, args) do
    {out, status} = System.cmd("git", args, cd: root, stderr_to_stdout: true)
    if status != 0, do: Mix.raise("gatehouse.reach: git #{hd(args)} failed: #{String.trim(out)}")
  end

  defp compare(base, selected, ref) do
    for line <- ReachReport.selected_lines(base),
        do: Mix.shell().info(String.replace(line, ~r/^[^,]+,/, "at the base,"))

    case ReachReport.wider(base, selected) do
      [] ->
        :ok

      packages ->
        Mix.raise(
          "gatehouse.reach: a changed library file selects over 5 % more tests than at #{ref} in: " <>
            Enum.join(packages, ", ")
        )
    end
  end
end
