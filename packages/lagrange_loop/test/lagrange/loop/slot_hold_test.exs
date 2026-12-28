# protects: coding-loop/FR-836 gc lists no slot while the process that took it lives, so an answer's slot is held from its take, and returns it by the store once that process is gone
defmodule Lagrange.Loop.SlotHoldTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Gc, Slot}
  alias Lagrange.Loop.Store.{Loop, TaskRun}

  setup %{dir: dir} do
    root = repo!(dir, %{})
    {:ok, root: root, pool: %{dir: Path.join(dir, "slots"), size: 1, warm: nil}}
  end

  # A `refused` loop with a run parked `waiting`, and its slot taken by this
  # process as an answer takes it, before the answer resumes the run.
  defp answering!(root, pool) do
    loop =
      Ash.create!(
        Loop,
        %{repo_root: root, changes: ["c"], base: "main", kind: "code", owner: System.pid()},
        action: :start
      )

    branch = "loop/c/#{String.slice(loop.id, 0, 8)}"

    run =
      Ash.create!(
        TaskRun,
        %{loop_id: loop.id, repo_root: root, change: "c", task: "1.1", branch: branch},
        action: :start
      )

    Ash.update!(run, %{ask: "which key?"}, action: :park)
    loop = Ash.update!(loop, %{outcome: :refused}, action: :finish)

    {:ok, slot} = Slot.take(pool, loop.id)
    :ok = Slot.switch(root, slot, {:create, branch, "main"})
    write!(slot, "lib/c.ex", "wip")
    %{loop: Ash.update!(loop, %{worktree: slot}, action: :place), slot: slot}
  end

  defp sweep(root, pool) do
    plan = Gc.plan(root, "main", slots: pool.dir, worktrees: false)
    Gc.apply(root, plan)
    plan
  end

  defp listed?(plan, slot), do: Enum.any?(plan, &(elem(&1, 0) == :slot and elem(&1, 1) == slot))

  defp exited_pid do
    {out, 0} = System.cmd("sh", ["-c", "echo $$"])
    String.trim(out)
  end

  @tag scenario: "coding-loop/FR-836/S1"
  test "gc leaves the slot an answer took before it resumed the run", %{root: root, pool: pool} do
    a = answering!(root, pool)

    plan = sweep(root, pool)

    refute listed?(plan, a.slot)
    assert Slot.owner(a.slot) == a.loop.id
    assert File.read!(Path.join(a.slot, "lib/c.ex")) == "wip"
  end

  @tag scenario: "coding-loop/FR-836/S2"
  test "gc returns the slot once its taker is gone", %{root: root, pool: pool} do
    a = answering!(root, pool)
    File.write!(a.slot <> ".hold", "#{exited_pid()} Thu Jan 1 00:00:00 1970")

    plan = sweep(root, pool)

    assert listed?(plan, a.slot)
    assert Slot.owner(a.slot) == nil
    assert git!(a.slot, ["branch", "--show-current"]) == ""
    assert git!(a.slot, ["rev-parse", "HEAD"]) == git!(root, ["rev-parse", "main"])
  end

  # Fault-injection: packages/lagrange_loop/lib/lagrange/loop/gc.ex -- slots/3 lists the slots of plan/3, which asks git
  test "the slots of ended loops are listed without git, as the watch asks each tick",
       %{root: root, pool: pool} do
    a = answering!(root, pool)
    assert Gc.slots(root, "main", pool.dir) == []

    File.write!(a.slot <> ".hold", "#{exited_pid()} Thu Jan 1 00:00:00 1970")
    File.rename!(Path.join(root, ".git"), Path.join(root, ".git-away"))
    assert Gc.slots(root, "main", pool.dir) == [{:slot, a.slot, "main", a.loop.id}]
  end
end
