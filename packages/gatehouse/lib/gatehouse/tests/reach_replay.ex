defmodule Gatehouse.Tests.ReachReplay do
  @moduledoc """
  The mutation replay of `testing/FR-1298`: it checks the node selection
  against faults injected on disk.

  It draws function nodes at random, with a seed, from the nodes the test
  files reach. For each one it writes a fault that raises at the start of
  every clause of that function, runs the test files the module-level
  closure selects for the file (a superset), and runs again alone, under the
  same fault, each test file that failed and that the node selection did not
  select. One that fails again is a miss; one that passes is named as not
  repeated, a failure from load. A test file that also fails without a fault
  is left out. Each file is written back in an `after`,
  so it is restored whatever the run's outcome.

  A tree with a changed or untracked file is refused before anything runs
  (`testing/FR-1357`): a person's edit would mix into the faults' verdicts.
  Each fault has a guard, a `/bin/sh` process that reads one line from the
  replay. Should the replay's process end in any way, `SIGKILL` included,
  the guard reads end of file and writes the original back if the file
  still holds the fault.

  Each `mix test` runs under a time limit, as the mutation runner's does
  (`Gatehouse.Mutation.Runner.mix_test/6`): the baseline under
  `baseline_timeout:` (30 minutes), each fault under `timeout:`, by default
  ten times the baseline and at least 30 seconds. A fault whose run times
  out runs again over only the test files a miss could come from, those the
  node selection did not select; when that run times out too, the fault is
  reported as timed out, since no run showed that it has no miss.
  """
  @moduledoc tier: :public

  alias Gatehouse.Config
  alias Gatehouse.Mutation.Runner
  alias Gatehouse.RawFile
  alias Gatehouse.Tests.Closure
  alias Gatehouse.Tests.Settings

  @fault "gatehouse.reach.replay: injected fault"
  @baseline_timeout 1_800_000

  @doc """
  Replays `count` faults drawn with `seed` over the tree at `root`.

  Returns a map:

    * `functions:` each function replayed;
    * `runs:` for each one whose fault compiled, `%{cause:, run:, selected:,
      failed:, open:}`: the counts of test files run and of those the node
      selection selected, the failed test files or `:timeout`, and, after a
      timeout, `{count, failed}` of the unselected test files run again,
      with the failed ones or `:timeout`;
    * `misses:` each `{cause, test}` a fault failed that the node selection
      missed, failing again when run alone under the same fault;
    * `not_repeated:` each `{cause, test}` the node selection missed that
      failed once and passed when run again alone under the same fault;
    * `invalid:` each function whose fault did not compile;
    * `timed_out:` each `{cause, tests}` whose unselected test files did not
      finish;
    * `timeout:` the time limit of a fault's run, in ms.

  `opts`: `ports:` and `cache:` go to `Closure.build/2`; `timeout:` and
  `baseline_timeout:` in ms.
  """
  def run(root, count, seed, opts \\ []) do
    clean!(root)
    build = Keyword.take(opts, [:ports, :cache])
    nodes = Closure.build(root, Keyword.put(build, :mode, :node))
    modules = Closure.build(root, Keyword.put(build, :mode, :module))

    faults =
      nodes
      |> candidates()
      |> shuffle(seed)
      |> Stream.map(&fault(root, &1))
      |> Stream.reject(&is_nil/1)
      |> Enum.take(count)
      |> Enum.map(&Map.put(&1, :run, run_set(modules, &1.path)))

    work = work_dir!()

    try do
      ctx = %{root: root, settings: nodes.settings, work: work}
      started = System.monotonic_time(:millisecond)
      tests = faults |> Enum.flat_map(& &1.run) |> Enum.uniq()
      broken = baseline(ctx, tests, opts[:baseline_timeout] || @baseline_timeout)
      elapsed = System.monotonic_time(:millisecond) - started

      ctx =
        Map.merge(ctx, %{broken: broken, timeout: opts[:timeout] || max(10 * elapsed, 30_000)})

      acc = %{
        functions: [],
        runs: [],
        misses: [],
        not_repeated: [],
        invalid: [],
        timed_out: [],
        timeout: ctx.timeout
      }

      Enum.reduce(faults, acc, fn fault, acc ->
        selected = MapSet.new(Closure.node_selection(nodes, fault.node))
        acc = %{acc | functions: acc.functions ++ [fault.cause]}
        outcome(acc, ctx, fault, selected, replay(ctx, fault, fault.run))
      end)
    after
      File.rm_rf(work)
    end
  end

  # The guards' copies of each file live here, outside the tree.
  defp work_dir! do
    name = "gatehouse-replay-#{System.pid()}-#{System.unique_integer([:positive])}"
    work = Path.join(System.tmp_dir!(), name)
    File.mkdir_p!(work)
    work
  end

  defp outcome(acc, _ctx, fault, _selected, :invalid),
    do: %{acc | invalid: acc.invalid ++ [fault.cause]}

  defp outcome(acc, ctx, fault, selected, {:ok, failed}) do
    failed = failed -- ctx.broken
    acc = again(acc, ctx, fault, Enum.reject(failed, &MapSet.member?(selected, &1)))
    add_run(acc, fault, selected, failed, nil)
  end

  # Which test files hung is unknown, so the ones a miss could come from
  # run again on their own.
  defp outcome(acc, ctx, fault, selected, :timeout) do
    open = Enum.reject(fault.run, &(MapSet.member?(selected, &1) or &1 in ctx.broken))

    case replay(ctx, fault, open) do
      {:ok, failed} ->
        acc
        |> again(ctx, fault, failed)
        |> add_run(fault, selected, :timeout, {length(open), failed})

      :timeout ->
        acc = %{acc | timed_out: acc.timed_out ++ [{fault.cause, open}]}
        add_run(acc, fault, selected, :timeout, {length(open), :timeout})

      :invalid ->
        outcome(acc, ctx, fault, selected, :invalid)
    end
  end

  # Each unselected test file that failed runs again alone under the same
  # fault: a miss when it fails again, not repeated when it passes (a
  # failure from load), timed out when the run does not finish.
  defp again(acc, ctx, fault, unselected) do
    Enum.reduce(unselected, acc, fn test, acc ->
      case replay(ctx, fault, [test]) do
        {:ok, []} -> %{acc | not_repeated: acc.not_repeated ++ [{fault.cause, test}]}
        {:ok, _failed} -> %{acc | misses: acc.misses ++ [{fault.cause, test}]}
        :timeout -> %{acc | timed_out: acc.timed_out ++ [{fault.cause, [test]}]}
        :invalid -> %{acc | misses: acc.misses ++ [{fault.cause, test}]}
      end
    end)
  end

  defp add_run(acc, fault, selected, failed, open) do
    run = %{
      cause: fault.cause,
      run: length(fault.run),
      selected: Enum.count(fault.run, &MapSet.member?(selected, &1)),
      failed: failed,
      open: open
    }

    %{acc | runs: acc.runs ++ [run]}
  end

  defp candidates(graph) do
    for {path, {:fun, _m, _name}} = node <- Closure.reached(graph),
        Path.extname(path) == ".ex",
        do: node
  end

  defp shuffle(nodes, seed) do
    :rand.seed(:exsss, {seed, seed, seed})
    nodes |> Enum.sort() |> Enum.shuffle()
  end

  defp run_set(modules, path),
    do: modules |> Closure.affected_in([path]) |> Enum.map(&elem(&1, 0)) |> Enum.sort()

  defp fault(root, {path, {:fun, m, name} = local} = node) do
    original = File.read!(Path.join(root, path))

    with {:ok, ast} <- Code.string_to_quoted(original),
         {mutated, hits} when hits > 0 <- inject(ast, [], m, name) do
      %{
        node: node,
        path: path,
        cause: Closure.node_cause(path, local),
        original: original,
        mutated: Macro.to_string(mutated) <> "\n"
      }
    else
      _ -> nil
    end
  end

  # Raises at the start of every `def` or `defp` clause of `name` in the
  # module `target`; returns the tree and the number of clauses changed.
  defp inject(
         {:defmodule, meta, [{:__aliases__, _, [head | _] = raw} = name_ast, body]},
         m,
         target,
         name
       )
       when is_atom(head) do
    {body, hits} = inject(body, m ++ raw, target, name)
    {{:defmodule, meta, [name_ast, body]}, hits}
  end

  defp inject({kind, meta, [head, [{:do, body} | rest]]} = ast, target, target, name)
       when kind in [:def, :defp] do
    if head_name(head) == name do
      raise = quote(do: raise(unquote(@fault)))
      {{kind, meta, [head, [{:do, {:__block__, [], [raise, body]}} | rest]]}, 1}
    else
      {ast, 0}
    end
  end

  defp inject({form, meta, args}, m, target, name) when is_list(args) do
    {args, hits} = inject(args, m, target, name)
    {{form, meta, args}, hits}
  end

  defp inject({left, right}, m, target, name) do
    {left, l} = inject(left, m, target, name)
    {right, r} = inject(right, m, target, name)
    {{left, right}, l + r}
  end

  defp inject(list, m, target, name) when is_list(list) do
    Enum.map_reduce(list, 0, fn item, hits ->
      {item, more} = inject(item, m, target, name)
      {item, hits + more}
    end)
  end

  defp inject(other, _m, _target, _name), do: {other, 0}

  defp head_name({:when, _, [call | _]}), do: head_name(call)

  defp head_name({name, _, args}) when is_atom(name) and (is_list(args) or is_atom(args)),
    do: name

  defp head_name(_), do: nil

  defp baseline(ctx, tests, timeout) do
    case run_tests(ctx, tests, timeout) do
      {:ok, failed} ->
        failed

      :invalid ->
        Mix.raise("gatehouse.reach.replay: the tree does not compile without a fault")

      :timeout ->
        Mix.raise("gatehouse.reach.replay: the run without a fault took over #{timeout} ms")
    end
  end

  # A changed or untracked file would mix into the faults' verdicts and may
  # be a fault a killed replay left behind (design D7).
  defp clean!(root) do
    git = RawFile.executable("git")

    case System.cmd(git, ["status", "--porcelain", "--untracked-files=all"],
           cd: root,
           stderr_to_stdout: true
         ) do
      {"", 0} ->
        :ok

      {out, 0} ->
        paths = out |> String.split("\n", trim: true) |> Enum.map(&String.slice(&1, 3..-1//1))

        Mix.raise(
          "gatehouse.reach.replay: the tree has changes; commit or remove them first: " <>
            Enum.join(paths, ", ")
        )

      {out, _status} ->
        Mix.raise("gatehouse.reach.replay: git status failed in #{root}: #{String.trim(out)}")
    end
  end

  defp replay(ctx, fault, tests) do
    full = Path.join(ctx.root, fault.path)
    guard = guard(ctx, full, fault)

    try do
      File.write!(full, fault.mutated)
      run_tests(ctx, tests, ctx.timeout)
    after
      File.write!(full, fault.original)
      release(guard)
    end
  end

  # The fault's guard (design D6): an OS process, so it outlives the BEAM.
  # It ignores the signals a terminal or a stop sends the group and waits for
  # one line. End of file means the replay died: it writes the original
  # back, if the file still holds the fault.
  @guard """
  trap '' INT TERM HUP
  if read -r _; then rm -f "$2" "$3"; exit 0; fi
  cmp -s "$1" "$3" && cat "$2" > "$1"
  rm -f "$2" "$3"
  """

  defp guard(ctx, full, fault) do
    n = System.unique_integer([:positive])
    original = Path.join(ctx.work, "original-#{n}")
    faulted = Path.join(ctx.work, "fault-#{n}")
    File.write!(original, fault.original)
    File.write!(faulted, fault.mutated)

    Port.open(
      {:spawn_executable, "/bin/sh"},
      [:binary, :exit_status, args: ["-c", @guard, "guard", full, original, faulted]]
    )
  end

  # After the original is back: the guard ends on the line, so it never acts
  # on a later fault of the same file.
  defp release(port) do
    Port.command(port, "done\n")

    receive do
      {^port, {:exit_status, _}} -> :ok
    end
  end

  # `{:ok, failed test files}`, `:invalid` when the run did not compile, or
  # `:timeout` when an app's run did not finish in `timeout` ms.
  defp run_tests(_ctx, [], _timeout), do: {:ok, []}

  defp run_tests(ctx, tests, timeout) do
    # The `:mix_test` override stands in for the child, for a test.
    mix_test = Config.override(:mix_test) || (&Runner.mix_test/5)

    tests
    |> Enum.group_by(&Settings.app_dir(ctx.settings, &1))
    |> Enum.reduce_while({:ok, []}, fn {app, app_tests}, {:ok, failed} ->
      case mix_test.(ctx.root, app, app_tests, env(ctx, app), timeout) do
        {:exit, 0, _out} ->
          {:cont, {:ok, failed}}

        {:exit, _status, out} ->
          if out =~ "== Compilation error" or out =~ "(CompileError)",
            do: {:halt, :invalid},
            else: {:cont, {:ok, failed ++ failed(out, app, app_tests)}}

        {:timeout, _out} ->
          {:halt, :timeout}
      end
    end)
  end

  defp failed(out, app, tests) do
    ~r/^\s+(test\/\S+_test\.exs):\d+/m
    |> Regex.scan(out, capture: :all_but_first)
    |> Enum.map(&Settings.in_app(app, hd(&1)))
    |> Enum.uniq()
    |> Enum.filter(&(&1 in tests))
  end

  defp env(ctx, app) do
    deps = Path.join(ctx.root, "deps")
    own = Path.join([ctx.root, app, "deps"])

    [
      {"MIX_ENV", "test"},
      {"MUTATION_PIDFILE", Path.join(ctx.work, "pid-#{System.unique_integer([:positive])}")},
      {"GATEHOUSE_TEST_PASSES", false},
      {"MIX_BUILD_PATH", false},
      {"MIX_BUILD_ROOT", false},
      {"MIX_EXS", false},
      {"MIX_LOCKFILE", false},
      {"MIX_DEPS_PATH", if(File.dir?(deps) and not File.dir?(own), do: deps, else: false)}
    ]
  end
end
