defmodule Gatehouse.Tests.ReachReplay do
  @moduledoc """
  The mutation replay of `testing/FR-1298`: it checks the node selection
  against faults injected on disk.

  It draws function nodes at random, with a seed, from the nodes the test
  files reach. For each one it writes a fault that raises at the start of
  every clause of that function and runs the test files a miss can come
  from: those the module-level closure selects for the file (a superset) and
  the node selection does not. Each one that fails runs again alone under the
  same fault; one that passes is named as not repeated, a failure from load.
  One that fails again runs alone without the fault, and is a miss when it
  passes there. Each file is written back in an `after`, so it is restored
  whatever the run's outcome.

  A tree with a changed or untracked file is refused before anything runs
  (`testing/FR-1357`): a person's edit would mix into the faults' verdicts.
  Each fault has a guard, a `/bin/sh` process that reads one line from the
  replay. Should the replay's process end in any way, `SIGKILL` included,
  the guard reads end of file and writes the original back if the file
  still holds the fault.

  Each `mix test` runs under a time limit (`timeout:`, 30 minutes), as the
  mutation runner's does (`Gatehouse.Mutation.Runner.mix_test/6`). A fault
  whose run times out is reported as timed out, since no run showed that it
  has no miss.
  """
  @moduledoc tier: :public

  alias Gatehouse.Config
  alias Gatehouse.Mutation.Runner
  alias Gatehouse.RawFile
  alias Gatehouse.Tests.Closure
  alias Gatehouse.Tests.Settings

  @fault "gatehouse.reach.replay: injected fault"
  @timeout 1_800_000

  @doc """
  Replays `count` faults drawn with `seed` over the tree at `root`.

  Returns a map:

    * `functions:` each function replayed;
    * `runs:` for each one whose fault compiled, `%{cause:, reached:,
      selected:, run:, failed:}`: the counts of test files in the module-level
      closure, of those the node selection selected and of the others, which
      ran, with the failed ones or `:timeout`;
    * `misses:` each `{cause, test}` a fault failed that the node selection
      missed, failing again when run alone under the same fault and passing
      without it;
    * `not_repeated:` each `{cause, test}` the node selection missed that
      failed once and passed when run again alone under the same fault;
    * `broken:` each `{cause, test}` that failed without the fault too;
    * `invalid:` each function whose fault did not compile;
    * `timed_out:` each `{cause, tests}` whose unselected test files did not
      finish;
    * `timeout:` the time limit of a run, in ms.

  `opts`: `ports:` and `cache:` go to `Closure.build/2`; `timeout:` in ms;
  `each:` a function called with each entry of `runs:` once it is known.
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
      |> Enum.map(&Map.put(&1, :reached, reached(modules, &1.path)))

    work = work_dir!()

    ctx = %{
      root: root,
      settings: nodes.settings,
      work: work,
      timeout: opts[:timeout] || @timeout,
      each: opts[:each] || fn _run -> :ok end
    }

    acc = %{
      functions: [],
      runs: [],
      misses: [],
      not_repeated: [],
      broken: [],
      invalid: [],
      timed_out: [],
      timeout: ctx.timeout
    }

    try do
      Enum.reduce(faults, acc, fn fault, acc ->
        selected = MapSet.new(Closure.node_selection(nodes, fault.node))
        open = Enum.reject(fault.reached, &MapSet.member?(selected, &1))
        acc = %{acc | functions: acc.functions ++ [fault.cause]}
        outcome(acc, ctx, fault, open, replay(ctx, fault, open))
      end)
    after
      File.rm_rf(work)
    end
  end

  defp work_dir! do
    work = Gatehouse.TempPath.path("gatehouse-replay")
    File.mkdir_p!(work)
    work
  end

  defp outcome(acc, _ctx, fault, _open, :invalid),
    do: %{acc | invalid: acc.invalid ++ [fault.cause]}

  defp outcome(acc, ctx, fault, open, {:ok, failed}),
    do: acc |> add_run(ctx, fault, open, failed) |> again(ctx, fault, failed)

  defp outcome(acc, ctx, fault, open, :timeout) do
    acc = %{acc | timed_out: acc.timed_out ++ [{fault.cause, open}]}
    add_run(acc, ctx, fault, open, :timeout)
  end

  defp again(acc, ctx, fault, failed) do
    Enum.reduce(failed, acc, fn test, acc ->
      with {:ok, [_ | _]} <- replay(ctx, fault, [test]),
           {:ok, []} <- run_tests(ctx, [test]) do
        %{acc | misses: acc.misses ++ [{fault.cause, test}]}
      else
        {:ok, []} -> %{acc | not_repeated: acc.not_repeated ++ [{fault.cause, test}]}
        {:ok, _failed} -> %{acc | broken: acc.broken ++ [{fault.cause, test}]}
        _timeout -> %{acc | timed_out: acc.timed_out ++ [{fault.cause, [test]}]}
      end
    end)
  end

  defp add_run(acc, ctx, fault, open, failed) do
    reached = length(fault.reached)

    run = %{
      cause: fault.cause,
      reached: reached,
      selected: reached - length(open),
      run: length(open),
      failed: failed
    }

    ctx.each.(run)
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

  defp reached(modules, path),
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

  # ⚠️ A changed or untracked file would mix into the faults' verdicts, and may be a fault
  # a killed replay left behind.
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
      run_tests(ctx, tests)
    after
      File.write!(full, fault.original)
      release(guard)
    end
  end

  # ⚠️ An OS process, so it outlives the BEAM: it ignores the group's signals and waits for
  # one line. End of file means the replay died: it writes the original back, if the file
  # still holds the fault.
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

  # ⚠️ After the original is back: the guard ends on the line, so it never acts on a later
  # fault of the same file.
  defp release(port) do
    Port.command(port, "done\n")

    receive do
      {^port, {:exit_status, _}} -> :ok
    end
  end

  defp run_tests(_ctx, []), do: {:ok, []}

  defp run_tests(ctx, tests) do
    mix_test = Config.override(:mix_test) || (&Runner.mix_test/5)

    tests
    |> Enum.group_by(&Settings.app_dir(ctx.settings, &1))
    |> Enum.reduce_while({:ok, []}, fn {app, app_tests}, {:ok, failed} ->
      case mix_test.(ctx.root, app, app_tests, env(ctx, app), ctx.timeout) do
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

  # A failed run that names no test file, as one whose helper stops, failed all.
  defp failed(out, app, tests) do
    named =
      ~r/^\s+(test\/\S+_test\.exs):\d+/m
      |> Regex.scan(out, capture: :all_but_first)
      |> Enum.map(&Settings.in_app(app, hd(&1)))

    case Enum.filter(tests, &(&1 in named)) do
      [] -> tests
      failed -> failed
    end
  end

  defp env(ctx, app) do
    deps = Path.join(ctx.root, "deps")
    own = Path.join([ctx.root, app, "deps"])

    [
      {"MIX_ENV", "test"},
      {"GATEHOUSE_TEST_PASSES", false},
      {"MIX_BUILD_PATH", false},
      {"MIX_BUILD_ROOT", false},
      {"MIX_EXS", false},
      {"MIX_LOCKFILE", false},
      {"MIX_DEPS_PATH", if(File.dir?(deps) and not File.dir?(own), do: deps, else: false)}
    ]
  end
end
