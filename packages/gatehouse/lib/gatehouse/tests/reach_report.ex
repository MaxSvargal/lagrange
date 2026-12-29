defmodule Gatehouse.Tests.ReachReport do
  @moduledoc """
  What `mix gatehouse.reach` prints (`testing/FR-1296`): the pairs a node
  closure adds to the module closure, the spread of the own reach and of
  the full closure over the test files not tagged `closure: :tree`, and how
  many of those each library file selects (`testing/FR-12207`).
  """
  @moduledoc tier: :public

  alias Gatehouse.Tests.Closure
  alias Gatehouse.Tests.Reach
  alias Gatehouse.Tests.Settings

  # The prefix of a marker leaf: no project path starts with a NUL byte.
  @mark <<0>>

  @selected "tests per changed library file, "

  @typedoc "The mean and the median number of tests a library file selects, by package."
  @type selected :: %{Path.t() => {float(), non_neg_integer()}}

  @doc """
  The `{test, file}` pairs whose file is in the node closure of `nodes` and
  not in the module closure of `modules`, split in two:

  - `:pairs`, those the node graph adds over the files the module graph
    scans: a node in such a file reaching what its module edges miss;
  - `:through`, the count of the others, which pass through a file the
    module graph does not scan (a file evaluated as code is a
    leaf there), and `:files`, each such file the node closures cross with
    the number of tests whose extra pairs cross it.
  """
  def compare(%Closure.Graph{mode: :node} = nodes, %Closure.Graph{mode: :module} = modules) do
    tests = measured(nodes)
    scanned = MapSet.new(Map.keys(modules.names))
    narrow = Closure.closures_in(modules, tests)
    {marked, crossed} = nodes |> outside(scanned, :mark) |> Closure.closures_in(tests) |> split()
    wide = Map.new(marked, &extra(&1, narrow))

    within =
      Map.new(Closure.closures_in(outside(nodes, scanned, :cut), tests), &extra(&1, narrow))

    pairs = for test <- Enum.sort(tests), file <- Enum.sort(within[test]), do: {test, file}
    through = Enum.sum(for test <- tests, do: MapSet.size(wide[test]) - MapSet.size(within[test]))

    files =
      for test <- tests,
          MapSet.size(wide[test]) > MapSet.size(within[test]),
          file <- crossed[test],
          reduce: %{} do
        acc -> Map.update(acc, file, 1, &(&1 + 1))
      end

    %{pairs: pairs, through: through, files: Enum.sort_by(files, fn {f, n} -> {-n, f} end)}
  end

  defp extra({test, closure}, narrow), do: {test, MapSet.difference(closure, narrow[test])}

  defp outside(%Closure.Graph{reach: reach} = graph, scanned, how) do
    edges =
      Map.new(reach.edges, fn {node, tos} ->
        case Enum.reject(Reach.file_of(node), &MapSet.member?(scanned, &1)) do
          [file] when tos != [] and how == :mark -> {node, [{@mark <> file, :file} | tos]}
          [_file] when how == :cut -> {node, []}
          _ -> {node, tos}
        end
      end)

    %{graph | reach: %{reach | edges: edges}}
  end

  defp split(closures) do
    pairs =
      Enum.map(closures, fn {test, closure} ->
        {marks, files} = Enum.split_with(closure, &String.starts_with?(&1, @mark))

        {{test, MapSet.new(files)},
         {test, Enum.map(marks, &String.replace_prefix(&1, @mark, ""))}}
      end)

    {Map.new(pairs, &elem(&1, 0)), Map.new(pairs, &elem(&1, 1))}
  end

  @doc """
  The p10, p50, p90 and max file counts of the own reach and of the full
  closure with and without the globals, one line each.
  """
  def stats(%Closure.Graph{mode: :node} = graph) do
    tests = measured(graph)
    globals = MapSet.new(graph.globals)
    full = Closure.closures_in(graph, tests)
    own = Reach.files_from(graph.reach, Map.new(tests, &{&1, [{:source, &1}]}))

    [
      {"own reach", Enum.map(tests, &MapSet.size(own[&1]))},
      {"full closure", Enum.map(tests, &MapSet.size(full[&1]))},
      {"full closure without the globals",
       Enum.map(tests, &MapSet.size(MapSet.difference(full[&1], globals)))}
    ]
    |> Enum.map(fn {label, counts} -> line(label, Enum.sort(counts)) end)
  end

  @doc "The mean and the median number of tests a changed file of each package's `lib` selects, the globals left out."
  @spec selected(%Closure.Graph{}) :: selected()
  def selected(%Closure.Graph{mode: :node, settings: settings} = graph) do
    reached = graph |> Closure.closures_in(measured(graph)) |> Enum.flat_map(&elem(&1, 1))
    tests = Enum.frequencies(reached)

    for(
      path <- Map.keys(graph.reach.scans) -- graph.globals,
      app = Settings.app_dir(settings, path),
      String.starts_with?(path, Settings.in_app(app, "lib/")),
      do: {if(app == "", do: ".", else: app), Map.get(tests, path, 0)}
    )
    |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
    |> Map.new(fn {app, counts} ->
      {app, {Float.round(Enum.sum(counts) / length(counts), 2), rank(Enum.sort(counts), 0.5)}}
    end)
  end

  @doc "A line for each package of `selected`, which `read/1` reads again."
  @spec selected_lines(selected()) :: [String.t()]
  def selected_lines(selected) do
    for {package, {mean, median}} <- Enum.sort(selected),
        do:
          "#{@selected}#{package}: mean #{:erlang.float_to_binary(mean, decimals: 2)}, median #{median}"
  end

  @doc "The figures in the output of a run that printed `selected_lines/1`."
  @spec read(String.t()) :: selected()
  def read(output) do
    for [_, package, mean, median] <-
          Regex.scan(~r/^#{@selected}(.+): mean ([\d.]+), median (\d+)$/m, output),
        into: %{},
        do: {package, {String.to_float(mean), String.to_integer(median)}}
  end

  @doc "The packages whose mean in `tree` is more than 5 % above that in `base`."
  @spec wider(selected(), selected()) :: [Path.t()]
  def wider(base, tree) do
    for {package, {mean, _}} <- Enum.sort(tree),
        {before, _} <- List.wrap(base[package]),
        round(mean * 100) * 100 > round(before * 100) * 105,
        do: package
  end

  defp measured(graph), do: graph.tests -- graph.tree

  defp line(label, []), do: "#{label}: no test files"

  defp line(label, sorted) do
    [p10, p50, p90] = Enum.map([0.1, 0.5, 0.9], &rank(sorted, &1))

    "#{label}: p10 #{p10}, p50 #{p50}, p90 #{p90}, max #{List.last(sorted)} files " <>
      "over #{length(sorted)} test files"
  end

  defp rank(sorted, p), do: Enum.at(sorted, max(ceil(p * length(sorted)) - 1, 0))
end
