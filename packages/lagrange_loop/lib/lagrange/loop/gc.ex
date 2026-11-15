defmodule Lagrange.Loop.Gc do
  @moduledoc """
  Finds what the loop left behind (`coding-loop/FR-026`): the worktrees
  and branches of runs that ended, and `loop/` branches the base already
  holds. A parked run, a live run and a branch the loop did not make are
  kept; a run whose runner died is named as interrupted and kept. A warm
  slot (`Lagrange.Loop.Slot`) is never removed as a worktree: the slot of
  a loop that ended goes back to its pool, and a parked run's loop keeps
  its slot (`coding-loop/FR-449`).
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.{Git, Slot, Worktree}
  require Ash.Query

  alias Lagrange.Loop.Store.{Loop, TaskRun}

  @parked [:waiting, :stalled]

  @doc """
  What `gc` would do in `root` against the local branch `base`:
  `{:worktree, path}`, `{:branch, name}`, `{:interrupted, loop_id}` and
  `{:parked, run, loop_id, ask}`, the ask's first line, and, with `slots:`
  (the pool directory), `{:slot, path, base}` for each slot whose holder is
  neither live, parked nor interrupted.
  """
  @spec plan(Path.t(), String.t(), keyword()) :: [tuple()]
  def plan(root, base, opts \\ []) do
    loops = Loop |> Ash.Query.for_read(:in_repo, %{repo_root: root}) |> Ash.read!()
    branches = local_branches(root)
    parked = parked_runs(root)
    {kept, ended, interrupted} = sort(loops, parked)
    keep = MapSet.new(Enum.flat_map(kept ++ interrupted, &own_branches/1))

    worktrees =
      for l <- ended,
          l.worktree,
          File.dir?(l.worktree),
          not Slot.slot?(l.worktree),
          uniq: true,
          do: {:worktree, l.worktree}

    holders = MapSet.new(kept ++ interrupted, & &1.id)

    slots =
      for {path, owner} <- Slot.held(opts[:slots]),
          not MapSet.member?(holders, owner),
          do: {:slot, path, base}

    gone =
      for b <- branches,
          not MapSet.member?(keep, b),
          b in Enum.flat_map(ended, &own_branches/1) or merged_loop_branch?(root, b, base),
          do: {:branch, b}

    held =
      for l <- kept, run <- Map.get(parked, l.id, []) do
        {:parked, String.slice(run.id, 0, 8), l.id,
         run.ask |> to_string() |> String.split("\n") |> hd()}
      end

    worktrees ++ slots ++ gone ++ Enum.map(interrupted, &{:interrupted, &1.id}) ++ held
  end

  @doc "Applies `plan`'s removals in `root`; interrupted runs are left in place."
  @spec apply(Path.t(), [tuple()]) :: :ok
  def apply(root, actions) do
    for {:worktree, path} <- actions, do: Git.run(root, ["worktree", "remove", "--force", path])
    for {:slot, path, base} <- actions, do: Slot.return(path, base)
    for {:branch, b} <- actions, do: Git.run(root, ["branch", "-D", b])
    :ok
  end

  @doc "Whether a task run of the loop `loop_id` waits on an ask or stalled (`coding-loop/FR-374`)."
  @spec parked?(Path.t(), String.t()) :: boolean()
  def parked?(root, loop_id), do: Map.has_key?(parked_runs(root), loop_id)

  defp sort(loops, parked) do
    Enum.reduce(loops, {[], [], []}, fn l, {kept, ended, interrupted} ->
      cond do
        l.outcome in @parked or Map.has_key?(parked, l.id) -> {[l | kept], ended, interrupted}
        is_nil(l.outcome) and alive?(l.owner) -> {[l | kept], ended, interrupted}
        is_nil(l.outcome) -> {kept, ended, [l | interrupted]}
        true -> {kept, [l | ended], interrupted}
      end
    end)
  end

  defp parked_runs(root) do
    TaskRun
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.Query.filter(state in ^@parked)
    |> Ash.read!()
    |> Enum.group_by(& &1.loop_id)
  end

  defp alive?(nil), do: false

  defp alive?(pid),
    do: match?({_, 0}, System.cmd("kill", ["-0", pid], stderr_to_stdout: true))

  defp own_branches(l) do
    run = String.slice(l.id, 0, 8)
    Enum.flat_map(l.changes, &[Worktree.branch(&1, run), "plan/#{&1}/#{run}"])
  end

  defp local_branches(root) do
    root
    |> Git.run!([
      "for-each-ref",
      "--format=%(refname:short)",
      "refs/heads/loop/",
      "refs/heads/plan/"
    ])
    |> String.split("\n", trim: true)
  end

  defp merged_loop_branch?(root, branch, base) do
    String.starts_with?(branch, "loop/") and
      match?({:ok, _}, Git.run(root, ["merge-base", "--is-ancestor", branch, base]))
  end
end
