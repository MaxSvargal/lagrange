defmodule Gatehouse.Worktrees.Prune do
  @moduledoc """
  Removes the finished lane worktrees of a repository (`testing/FR-1060`).
  The one caller of `Gatehouse.Worktrees.remove/2`: `mix gatehouse.lanes.prune`,
  a landing (`testing/FR-1340`), `mix gatehouse.lane.new` under disk pressure
  (`testing/FR-1341`) and the seat's daily run (`testing/FR-1342`) all judge
  with `Gatehouse.Worktrees.plan/2`, so none can loosen it. Each worktree is
  judged, acted on and reported before the next (`testing/FR-12283`).

  Options: `:dry_run` removes nothing; `:only` is a list of branch names that
  narrows which judged entries are reported and removed, never widens them;
  `:report` is the function that gets each line (default `Mix.shell()`);
  `:removal` holds the options of `Gatehouse.Worktrees.remove/3`;
  `:budget_ms` starts no worktree after that time (one is always done) and
  keeps the place in the git directory, so the next run begins after it.
  """
  @moduledoc tier: :internal

  alias Gatehouse.{Disk, Worktrees}

  @cursor "gatehouse-prune-cursor"

  @type result :: %{
          freed: non_neg_integer(),
          removed: [Path.t()],
          kept: [{Path.t(), String.t()}]
        }

  @spec run(Path.t(), keyword()) :: result()
  def run(root, opts \\ []) do
    dry? = Keyword.get(opts, :dry_run, false)
    only = Keyword.get(opts, :only)
    report = Keyword.get(opts, :report, fn line -> Mix.shell().info(line) end)
    removal = Keyword.get(opts, :removal, [])
    budget = Keyword.get(opts, :budget_ms)
    deadline = budget && now() + budget
    cursor = budget && Path.join(Worktrees.common_dir(root), @cursor)

    wanted? = &(only == nil or &1.branch in only)

    {main, count, judged} =
      Worktrees.plan(root, fn linked -> linked |> Enum.filter(wanted?) |> resume(cursor) end)

    act = &step(root, &1, &1.verdict, {dry?, removal}, report, &2)
    empty = %{freed: 0, removed: [], kept: []}
    acc = if wanted?.(main), do: act.(main, empty), else: empty

    {acc, done, last} =
      Enum.reduce_while(judged, {acc, 0, nil}, fn entry, {acc, done, _last} ->
        next = {act.(entry, acc), done + 1, entry.path}
        if deadline && now() >= deadline, do: {:halt, next}, else: {:cont, next}
      end)

    left = count - done

    if left > 0,
      do: report.("#{left} worktrees left for the next run (time budget of #{budget} ms reached)")

    if cursor && not dry?, do: keep_place(cursor, left, last)
    acc
  end

  defp now, do: System.monotonic_time(:millisecond)

  defp resume(linked, nil), do: linked

  defp resume(linked, cursor) do
    sorted = Enum.sort_by(linked, & &1.path)

    case File.read(cursor) do
      {:ok, last} ->
        {before, later} = Enum.split_with(sorted, &(&1.path <= last))
        later ++ before

      {:error, _} ->
        sorted
    end
  end

  defp keep_place(cursor, 0, _last), do: File.rm(cursor)
  defp keep_place(cursor, _left, last), do: File.write(cursor, last)

  defp step(_root, entry, {:keep, reason}, _dry?, report, acc) do
    report.("keep #{entry.path}: #{reason}")
    %{acc | kept: [{entry.path, reason} | acc.kept]}
  end

  defp step(_root, entry, :remove, {true, _removal}, report, acc) do
    bytes = size(entry.path)
    report.("would remove #{entry.path} (#{Disk.size(bytes)})")
    %{acc | freed: acc.freed + bytes, removed: [entry.path | acc.removed]}
  end

  defp step(root, entry, :remove, {false, removal}, report, acc) do
    bytes = size(entry.path)

    case Worktrees.remove(root, entry, removal) do
      {:ok, branch} ->
        report.(
          "removed #{entry.path} (#{Disk.size(bytes)})" <>
            if(branch == :branch_kept and entry.branch,
              do: "; branch #{entry.branch} kept",
              else: ""
            )
        )

        %{acc | freed: acc.freed + bytes, removed: [entry.path | acc.removed]}

      {:refused, message} ->
        report.("kept #{entry.path}: git refused: #{message}")
        %{acc | kept: [{entry.path, "git refused: " <> message} | acc.kept]}
    end
  end

  defp size(path) do
    case System.cmd("du", ["-sk", path], stderr_to_stdout: true) do
      {out, 0} -> out |> String.split() |> hd() |> String.to_integer() |> Kernel.*(1024)
      _ -> 0
    end
  end
end
