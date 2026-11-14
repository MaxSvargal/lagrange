# protects: coding-loop/FR-449 gc returns the warm slot of a loop that ended, detached at the base, and a loop whose run waits on an ask keeps its slot; gc --dry-run lists the return
defmodule Lagrange.Loop.ReapSlotsTest do
  use Lagrange.Loop.Case, async: false

  import ExUnit.CaptureIO

  alias Lagrange.Loop.{HostProfile, Slot}
  alias Lagrange.Loop.Store.{Loop, TaskRun}

  setup %{dir: dir} do
    profile = Path.join(dir, "loop_host.exs")
    File.write!(profile, "[slots: 1]\n")
    LagrangeTestKit.Env.with_env(%{"LAGRANGE_LOOP_HOST" => profile})
    root = repo!(dir, %{})
    {:ok, root: root, pool: HostProfile.pool(HostProfile.load!(root))}
  end

  defp loop_in_slot!(root, pool) do
    loop =
      Ash.create!(
        Loop,
        %{repo_root: root, changes: ["c"], base: "main", kind: "code", owner: System.pid()},
        action: :start
      )

    branch = "loop/c/#{String.slice(loop.id, 0, 8)}"
    {:ok, slot} = Slot.take(pool, loop.id)
    :ok = Slot.switch(root, slot, {:create, branch, "main"})
    write!(slot, "lib/c.ex", "c")
    git!(slot, ["add", "-A"])
    git!(slot, ["commit", "-q", "-m", "c: task 1.1"])
    loop = Ash.update!(loop, %{worktree: slot}, action: :place)
    %{loop: loop, slot: slot, branch: branch}
  end

  defp gc(root, args),
    do: File.cd!(root, fn -> capture_io(fn -> Mix.Tasks.Lagrange.Loop.run(["gc" | args]) end) end)

  @tag scenario: "coding-loop/FR-449/S1"
  test "an ended loop's slot goes back to the pool detached at the base", %{
    root: root,
    pool: pool
  } do
    l = loop_in_slot!(root, pool)
    Ash.update!(l.loop, %{outcome: :failed}, action: :finish)

    dry = gc(root, ["--dry-run"])
    assert dry =~ "would return slot #{l.slot} detached at main"
    assert Slot.owner(l.slot) == l.loop.id

    out = gc(root, [])
    assert out =~ "returned slot #{l.slot} detached at main"
    refute out =~ "removed worktree"
    assert Slot.owner(l.slot) == nil
    assert File.dir?(l.slot)
    assert git!(l.slot, ["rev-parse", "HEAD"]) == git!(root, ["rev-parse", "main"])
    assert git!(l.slot, ["branch", "--show-current"]) == ""
    assert {:ok, _} = Slot.take(pool, Ecto.UUID.generate())
  end

  @tag scenario: "coding-loop/FR-449/S2"
  test "an ended loop with a waiting run keeps its slot", %{root: root, pool: pool} do
    l = loop_in_slot!(root, pool)

    run =
      Ash.create!(
        TaskRun,
        %{loop_id: l.loop.id, repo_root: root, change: "c", task: "1.1", branch: l.branch},
        action: :start
      )

    Ash.update!(run, %{ask: "which key?", ref: "refs/loop/x/1.1"}, action: :park)
    Ash.update!(l.loop, %{outcome: :failed}, action: :finish)

    out = gc(root, [])
    assert out =~ "parked: run #{String.slice(run.id, 0, 8)}"
    refute out =~ "slot"
    assert Slot.owner(l.slot) == l.loop.id
    assert git!(l.slot, ["branch", "--show-current"]) == l.branch
    assert :full = Slot.take(pool, Ecto.UUID.generate())
  end
end
