defmodule Gatehouse.CodeLinks.Runs do
  @moduledoc """
  The links only a run shows (`testing/FR-12206`): the modules a test file
  ran and its closure does not hold, kept in the `tests: [recorded_links:]`
  file as rows of test file, module and date.
  """

  alias Gatehouse.AtomicFile
  alias Gatehouse.CodeLinks.Graph
  alias Gatehouse.Config
  alias Gatehouse.Mutation.Runner
  alias Gatehouse.TempPath
  alias Gatehouse.Tests.Closure
  alias Gatehouse.Tests.CoverageRecorder
  alias Gatehouse.Tests.Reach
  alias Gatehouse.Tests.Settings

  @deadline 30 * 60_000

  @type link :: {Path.t(), String.t()}

  @doc "The recorded links of the files of `closure`, as `Gatehouse.CodeLinks.Graph.build/3` takes them."
  @spec links(%Closure.Graph{}) :: [tuple()]
  def links(%{root: root, reach: %{scans: scans}}) do
    for {test, module} <- rows(root),
        is_map_key(scans, test),
        do: {{:source, test}, {module, :all}, :recorded}
  end

  @doc """
  Holds the node closure `closure` against `ran`, the modules each test file
  ran. `run` runs one test file alone and gives those of the modules it is
  handed that ran: only such a one is `missing`. `given` are the recorded links
  of which another source gives all of the module, `failed` the runs that gave
  nothing, with why.
  """
  @spec compare(
          %Closure.Graph{},
          %{Path.t() => [String.t()]},
          (Path.t(), [String.t()] -> {:ok, [String.t()]} | {:error, String.t()})
        ) :: %{missing: [link()], given: [link()], failed: [{Path.t(), String.t()}]}
  def compare(%Closure.Graph{mode: :node} = closure, ran, run) do
    modules = modules(closure)
    walked = MapSet.difference(MapSet.new(closure.tests), MapSet.new(closure.tree))
    ran = for {test, names} <- Enum.sort(ran), test in walked, do: {test, names}
    held = held(closure, Enum.map(ran, &elem(&1, 0)), [:all, :fun])

    alone =
      for {test, names} <- ran,
          lost = Enum.filter(names, &(is_map_key(modules, &1) and modules[&1] not in held[test])),
          lost != [],
          do: {test, lost, run.(test, lost)}

    rows = Enum.filter(rows(closure.root), fn {test, _module} -> test in walked end)
    without = held(unrecorded(closure), rows |> Enum.map(&elem(&1, 0)) |> Enum.uniq(), [:all])

    %{
      missing:
        for({test, lost, {:ok, again}} <- alone, name <- lost, name in again, do: {test, name}),
      given: Enum.filter(rows, fn {test, name} -> modules[name] in without[test] end),
      failed: for({test, _lost, {:error, why}} <- alone, do: {test, why})
    }
  end

  # The closure without the links only a run shows.
  defp unrecorded(%{links: %{links: links}, reach: reach} = closure) do
    edges =
      Map.new(links, fn {from, tos} ->
        {from, for({to, sources} <- tos, sources != [:recorded], do: to)}
      end)

    %{closure | reach: %{reach | edges: edges}}
  end

  # The modules each test's closure holds: one it reaches a node of the `kinds`
  # of, or the file of, or a global's.
  defp held(%{reach: reach} = closure, tests, kinds) do
    globals = MapSet.new(closure.globals)
    defined = defined(closure)

    always =
      for {:source, path} = node <- Map.keys(reach.edges),
          path in globals,
          {_, {:all, parts}} <- reach.edges[node],
          do: parts

    held = fn nodes, edges ->
      %Reach{edges: edges}
      |> Reach.reach(nodes)
      |> Enum.flat_map(&runs(&1, kinds, defined))
      |> Enum.concat(always)
    end

    # ⚠️ Each task takes a copy of the edges, so there are as many as schedulers.
    edges = reach.edges

    tests
    |> Enum.map(&{&1, Closure.node_starts(closure, &1)})
    |> Enum.chunk_every(div(length(tests), System.schedulers_online()) + 1)
    |> Task.async_stream(
      fn chunk -> for {test, nodes} <- chunk, do: {test, MapSet.new(held.(nodes, edges))} end,
      timeout: :infinity
    )
    |> Enum.flat_map(fn {:ok, chunk} -> chunk end)
    |> Map.new()
  end

  defp runs({path, :file}, _kinds, defined), do: Map.get(defined, path, [])

  defp runs({_path, local}, kinds, _defined) when is_tuple(local),
    do: if(elem(local, 0) in kinds, do: [elem(local, 1)], else: [])

  defp runs(_node, _kinds, _defined), do: []

  # Each module of the graph by its name.
  defp modules(closure) do
    for {_path, modules} <- defined(closure),
        parts <- modules,
        into: %{},
        do: {Graph.name(parts), parts}
  end

  # The modules each file defines.
  defp defined(%{links: %{links: links}}) do
    for {{:source, path}, tos} <- links, into: %{} do
      {path, for({{^path, {:all, parts}}, _sources} <- tos, do: parts)}
    end
  end

  @doc "Runs `test` of the project at `root` in a VM of its own and gives which of `modules` it ran."
  @spec alone(Path.t(), Path.t(), [String.t()]) :: {:ok, [String.t()]} | {:error, String.t()}
  def alone(root, test, modules) do
    app = Settings.app_dir(Settings.get(root), test)
    mix_test = Config.override(:mix_test) || (&Runner.mix_test/5)

    TempPath.with_path("coverage-alone", fn dir ->
      File.mkdir_p!(dir)
      CoverageRecorder.ask(dir, modules)
      env = [{"GATEHOUSE_COVERAGE_DIR", dir} | Runner.base_env(root, app, [])]
      ended = mix_test.(root, app, [test], env, @deadline)

      if Path.wildcard(Path.join(dir, "*.etf")) == [],
        do: {:error, why(ended)},
        else: {:ok, Map.get(CoverageRecorder.assemble(dir).tests, test, [])}
    end)
  end

  defp why({:timeout, _out}), do: "ran over #{div(@deadline, 60_000)} minutes"

  defp why({:exit, status, out}),
    do: out |> String.split("\n", trim: true) |> List.last("exit #{status}")

  @doc "Adds `missing` to the recorded links of the project at `root`, each with today's date."
  @spec add(Path.t(), [link()]) :: :ok
  def add(_root, []), do: :ok

  def add(root, missing) do
    {head, rows} = root |> lines() |> Enum.split_with(&String.starts_with?(&1, "#"))
    new = for {test, module} <- missing, do: Enum.join([test, module, Date.utc_today()], "\t")
    AtomicFile.write!(file(root), Enum.map(head ++ Enum.sort(rows ++ new), &[&1, "\n"]))
  end

  defp rows(root) do
    for row <- lines(root),
        not String.starts_with?(row, "#"),
        [test, module | _date] <- [String.split(row, "\t")],
        do: {test, module}
  end

  defp lines(root) do
    case File.read(file(root)) do
      {:ok, text} -> String.split(text, "\n", trim: true)
      {:error, _reason} -> []
    end
  end

  defp file(root), do: Path.join(root, Settings.get(root).recorded_links)
end
