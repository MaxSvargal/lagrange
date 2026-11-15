defmodule Gatehouse.Tests.ReachReplay do
  @moduledoc """
  The mutation replay of `testing/FR-1298`: it checks the node selection
  against faults injected on disk.

  It draws function nodes at random, with a seed, from the nodes the test
  files reach. For each one it writes a fault that raises at the start of
  every clause of that function, runs the test files the module-level
  closure selects for the file (a superset), and names each test file that
  failed and that the node selection did not select. A test file that also
  fails without a fault is left out. Each file is written back in an `after`,
  so it is restored whatever the run's outcome.
  """
  @moduledoc tier: :public

  alias Gatehouse.Tests.Closure
  alias Gatehouse.Tests.Settings

  @fault "gatehouse.reach.replay: injected fault"

  @doc """
  Replays `count` faults drawn with `seed` over the tree at `root`.

  Returns `%{functions: [cause], misses: [{cause, test}], invalid: [cause]}`:
  each function replayed, each test file a fault failed that the node
  selection missed, and each function whose fault did not compile. `opts`:
  `ports:` and `cache:` go to `Closure.build/2`.
  """
  def run(root, count, seed, opts \\ []) do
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

    broken = faults |> Enum.flat_map(& &1.run) |> Enum.uniq() |> baseline(root, nodes.settings)

    Enum.reduce(faults, %{functions: [], misses: [], invalid: []}, fn fault, acc ->
      acc = %{acc | functions: acc.functions ++ [fault.cause]}

      case replay(root, nodes.settings, fault) do
        :invalid ->
          %{acc | invalid: acc.invalid ++ [fault.cause]}

        {:ok, failed} ->
          selected = MapSet.new(Closure.node_selection(nodes, fault.node))

          missed =
            for test <- failed -- broken,
                not MapSet.member?(selected, test),
                do: {fault.cause, test}

          %{acc | misses: acc.misses ++ missed}
      end
    end)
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

  defp baseline(tests, root, settings) do
    case run_tests(root, settings, tests) do
      {:ok, failed} -> failed
      :invalid -> Mix.raise("gatehouse.reach.replay: the tree does not compile without a fault")
    end
  end

  defp replay(root, settings, fault) do
    full = Path.join(root, fault.path)

    try do
      File.write!(full, fault.mutated)
      run_tests(root, settings, fault.run)
    after
      File.write!(full, fault.original)
    end
  end

  # `{:ok, failed test files}` or `:invalid` when the run did not compile.
  defp run_tests(_root, _settings, []), do: {:ok, []}

  defp run_tests(root, settings, tests) do
    tests
    |> Enum.group_by(&Settings.app_dir(settings, &1))
    |> Enum.reduce_while({:ok, []}, fn {app, app_tests}, {:ok, failed} ->
      files = if app == "", do: app_tests, else: Enum.map(app_tests, &Path.relative_to(&1, app))

      {out, status} =
        System.cmd("mix", ["test" | files],
          cd: Path.join(root, app),
          env: env(root, app),
          stderr_to_stdout: true
        )

      cond do
        status == 0 -> {:cont, {:ok, failed}}
        out =~ "== Compilation error" or out =~ "(CompileError)" -> {:halt, :invalid}
        true -> {:cont, {:ok, failed ++ failed(out, app, app_tests)}}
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

  defp env(root, app) do
    deps = Path.join(root, "deps")
    own = Path.join([root, app, "deps"])

    [
      {"MIX_ENV", "test"},
      {"GATEHOUSE_TEST_PASSES", nil},
      {"MIX_BUILD_PATH", nil},
      {"MIX_BUILD_ROOT", nil},
      {"MIX_EXS", nil},
      {"MIX_LOCKFILE", nil},
      {"MIX_DEPS_PATH", if(File.dir?(deps) and not File.dir?(own), do: deps)}
    ]
  end
end
