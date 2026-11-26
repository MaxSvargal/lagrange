defmodule Gatehouse.Tests.Risk do
  @moduledoc """
  Likely failures first (`testing/FR-1073`). Each selected test file gets a
  rank: 0 when it failed in its last run or is itself in the change
  (`testing/FR-1238`), 1 when it or a file it references
  directly is in the change, the reference distance to the nearest changed
  file after that, and `:last` with no reference path to the change. The
  change is every file changed since the merge base of `HEAD` and
  `origin/main`. Lanes are built per rank and start in rank order; lanes
  that share a directory, a fixed partition and their arguments run one
  after another, so a split lane never runs beside itself. An item whose
  partition is handed out at its start runs beside any (`testing/FR-1243`).
  """
  @moduledoc tier: :public

  alias Gatehouse.Tests.Closure.Graph
  alias Gatehouse.Tests.Settings
  alias Gatehouse.Tests.Store

  @type rank :: non_neg_integer() | :last

  @doc "`%{test => rank}` for `tests` of `graph`, `changed` the changed paths, `store` the failure records."
  @spec ranks(%Graph{}, [Path.t()], Path.t(), [Path.t()]) :: %{Path.t() => rank()}
  def ranks(%Graph{} = graph, changed, store, tests) do
    distance = distances(graph, changed)
    own = MapSet.new(changed, &Path.relative_to(&1, graph.root))

    Map.new(tests, fn test ->
      rank =
        cond do
          Store.failed?(store, test) -> 0
          MapSet.member?(own, test) -> 0
          near = nearest(graph, distance, test) -> max(near, 1)
          true -> :last
        end

      {test, rank}
    end)
  end

  # Through the test helper, a test sits one reference past it.
  defp nearest(graph, distance, test) do
    helper = Settings.in_app(Settings.app_dir(graph.settings, test), "test/test_helper.exs")
    by_helper = distance[helper] && distance[helper] + 1
    [distance[test], by_helper] |> Enum.reject(&is_nil/1) |> Enum.min(fn -> nil end)
  end

  # Breadth first from the changed files along the reversed references: a
  # file's distance is the fewest references from it to a changed file.
  defp distances(graph, changed) do
    reverse =
      for {from, tos} <- graph.edges, to <- tos, reduce: %{} do
        acc -> Map.update(acc, to, [from], &[from | &1])
      end

    start = Map.new(changed, &{Path.relative_to(&1, graph.root), 0})
    spread(reverse, Map.keys(start), start, 1)
  end

  defp spread(_reverse, [], seen, _distance), do: seen

  defp spread(reverse, frontier, seen, distance) do
    next =
      for path <- frontier,
          from <- Map.get(reverse, path, []),
          not is_map_key(seen, from),
          uniq: true,
          do: from

    spread(reverse, next, Enum.reduce(next, seen, &Map.put(&2, &1, distance)), distance + 1)
  end

  @doc """
  The absolute paths changed since the merge base of `HEAD` and
  `origin/main` in the repository holding `root`; none when there is no
  such base, so every file but a recorded failure ranks last.
  """
  @spec changed(Path.t()) :: [Path.t()]
  def changed(root) do
    with {:ok, base} <- git(root, ["merge-base", "HEAD", "origin/main"]),
         {:ok, top} <- git(root, ["rev-parse", "--show-toplevel"]),
         {:ok, paths} <- Gatehouse.ChangedFiles.list(String.trim(base), root) do
      Enum.map(paths, &Path.join(String.trim(top), &1))
    else
      _ -> []
    end
  end

  defp git(dir, args) do
    case System.cmd("git", args, cd: dir, stderr_to_stdout: true) do
      {out, 0} -> {:ok, out}
      {out, _status} -> {:error, out}
    end
  end

  @doc "`files` grouped by rank, `[{rank, files}]` lowest rank first; `key` maps a file to its key in `ranks`."
  @spec groups([Path.t()], (Path.t() -> Path.t()), map()) :: [{rank(), [Path.t()]}]
  def groups(files, key, ranks) do
    files
    |> Enum.group_by(&Map.get(ranks, key.(&1), :last))
    |> Enum.sort_by(&elem(&1, 0))
  end

  @doc "The lane name of `name`'s files of `rank`."
  def named(name, rank), do: "#{name}-r#{rank}"

  @doc """
  `plain` in its own order, the queue's, with the `gate` lanes among them: a
  gate lane split into one lane per rank it holds, each started after the
  last plain lane of its rank or a lower one. A lane's ranks come from its
  run file; a lane with none ranks last.
  """
  def order(plain, gate) do
    runs = runs(plain ++ gate)

    ranks =
      for {{_name, _dir, _args, env} = lane, place} <- Enum.with_index(plain, 1),
          machine_global(env) == nil,
          do: {rank(lane, runs), place}

    plain = for {lane, place} <- Enum.with_index(plain, 1), do: {lane, {place, 0, 0}}

    parts =
      for lane <- gate, part <- split(lane, runs) do
        rank = rank(part, runs)
        {part, {for({at, place} <- ranks, at <= rank, reduce: 0, do: (_ -> place)), 1, rank}}
      end

    (plain ++ parts) |> Enum.sort_by(&elem(&1, 1)) |> Enum.map(&elem(&1, 0))
  end

  defp split({name, dir, args, env} = lane, runs) when is_list(args) do
    case groups(files(args), &absolute(lane, runs, &1), ranks_of(lane, runs)) do
      [_one] ->
        [lane]

      [] ->
        [lane]

      groups ->
        others = Enum.reject(args, &test_file?/1)
        for {rank, files} <- groups, do: {named(name, rank), dir, others ++ files, env}
    end
  end

  defp split(lane, _runs), do: [lane]

  defp rank({_name, _dir, args, _env} = lane, runs) when is_list(args) do
    ranks = ranks_of(lane, runs)

    args
    |> files()
    |> Enum.map(&Map.get(ranks, absolute(lane, runs, &1), :last))
    |> Enum.min(fn -> :last end)
  end

  defp rank(_lane, _runs), do: :last

  defp runs(lanes) do
    for {_name, _dir, _args, env} <- lanes,
        {"GATEHOUSE_TEST_PASSES", run} <- [List.keyfind(env, "GATEHOUSE_TEST_PASSES", 0)],
        into: %{} do
      record = run |> File.read!() |> :erlang.binary_to_term()
      {run, {record.root, Map.get(record, :ranks, %{})}}
    end
  end

  defp ranks_of(lane, runs), do: lane |> run(runs) |> elem(1)

  defp absolute({_name, dir, _args, _env} = lane, runs, file) do
    {root, _ranks} = run(lane, runs)
    Path.expand(file, Path.join(root, dir))
  end

  defp run({_name, _dir, _args, env}, runs) do
    case List.keyfind(env, "GATEHOUSE_TEST_PASSES", 0) do
      {_, run} -> Map.fetch!(runs, run)
      nil -> {"/", %{}}
    end
  end

  defp files(args), do: Enum.filter(args, &test_file?/1)
  defp test_file?(arg), do: String.ends_with?(arg, ".exs")

  @doc """
  The `MIX_TEST_PARTITION` of a queue item whose partition is handed out
  when it starts (`testing/FR-1243`, design D3).
  """
  @pooled "pool"
  def pooled, do: @pooled

  @machine_global "GATEHOUSE_MACHINE_GLOBAL_AT_ONCE"

  @doc "The env entry of a machine-global item of which at most `at_once` run at once (`testing/FR-1508`)."
  def machine_global_env(at_once), do: {@machine_global, "#{at_once}"}

  @doc "How many machine-global items run at once beside the item of `env`, nil for any other item."
  def machine_global(env) do
    with {_, at_once} <- List.keyfind(env, @machine_global, 0), do: String.to_integer(at_once)
  end

  @doc """
  For each of `lanes`, the index of the lane before it that shares its
  directory, `MIX_TEST_PARTITION` and arguments other than test files, or
  `nil`: such a lane starts once that one has finished. An item whose
  partition is handed out (`pooled/0`) waits for none (`testing/FR-1243`), nor
  does a machine-global item, which the pool bounds (`testing/FR-1508`).
  """
  def after_lanes(lanes) do
    {indexes, _last} =
      lanes
      |> Enum.with_index()
      |> Enum.map_reduce(%{}, fn {lane, index}, last ->
        case chain(lane) do
          nil -> {nil, last}
          key -> {Map.get(last, key), Map.put(last, key, index)}
        end
      end)

    indexes
  end

  defp chain({_name, dir, args, env}) when is_list(args) do
    case List.keyfind(env, "MIX_TEST_PARTITION", 0) do
      {_, @pooled} ->
        nil

      found ->
        if machine_global(env) == nil,
          do: {dir, found && elem(found, 1), Enum.reject(args, &test_file?/1)}
    end
  end

  defp chain(_lane), do: nil
end
