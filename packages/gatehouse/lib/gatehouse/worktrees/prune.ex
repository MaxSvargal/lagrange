defmodule Gatehouse.Worktrees.Prune do
  @moduledoc """
  Removes the finished lane worktrees of a repository (`testing/FR-1060`).
  The one caller of `Gatehouse.Worktrees.remove/2`: `mix gatehouse.lanes.prune`,
  a landing (`testing/FR-1340`), `mix gatehouse.lane.new` under disk pressure
  (`testing/FR-1341`) and the seat's daily run (`testing/FR-1342`) all judge
  with `Gatehouse.Worktrees.plan/1`, so none can loosen it.

  Options: `:dry_run` removes nothing; `:only` is a list of branch names that
  narrows which judged entries are reported and removed, never widens them;
  `:report` is the function that gets each line (default `Mix.shell()`);
  `:removal` holds the options of `Gatehouse.Worktrees.remove/3`.
  """
  @moduledoc tier: :internal

  alias Gatehouse.{Disk, Worktrees}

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

    entries =
      root
      |> Worktrees.plan()
      |> Enum.filter(&(only == nil or &1.branch in only))

    Enum.reduce(entries, %{freed: 0, removed: [], kept: []}, fn entry, acc ->
      step(root, entry, entry.verdict, {dry?, removal}, report, acc)
    end)
  end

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
