# protects: coding-loop/FR-587 a parked loop keeps its uncommitted changes under the run's kept ref and returns its slot, and an answer takes a slot of its own; guards: coding-loop/FR-449 and coding-loop/FR-374 gc returns a parked loop's slot after its changes are kept, its branch and run left as they were
defmodule Lagrange.Loop.ParkedSlotTest do
  use Lagrange.Loop.Case,
    async: false,
    reason:
      "sets LAGRANGE_LOOP_HOST and runs `mix lagrange.loop gc` from the fixture repo through File.cd!"

  import ExUnit.CaptureIO

  alias Lagrange.Loop.{HostProfile, Slot}
  alias Lagrange.Loop.Store.{Loop, TaskRun}

  @scr "openspec/changes/c/scr/001-why.md"

  setup %{dir: dir} do
    profile = Path.join(dir, "loop_host.exs")
    File.write!(profile, "[slots: 1]\n")
    LagrangeTestKit.Env.with_env(%{"LAGRANGE_LOOP_HOST" => profile})

    root =
      repo!(dir, %{"c" => %{tasks: tasks(["2.1 Edit `lib/a.ex`", "2.2 Edit `lib/b.ex`"])}})

    {:ok, root: root, pool: HostProfile.pool(HostProfile.load!(root))}
  end

  # A loop of change `c` in the pool's slot, one task committed on its branch,
  # `lib/c.ex` edited, uncommitted, and a run of it parked on `ask` under its kept ref.
  defp parked_in_slot!(root, pool, outcome, ask) do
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
    write!(slot, "lib/c.ex", "wip")
    loop = Ash.update!(loop, %{worktree: slot}, action: :place)

    run =
      Ash.create!(
        TaskRun,
        %{loop_id: loop.id, repo_root: root, change: "c", task: "2.1", branch: branch},
        action: :start
      )

    ref = "refs/loop/#{String.slice(run.id, 0, 8)}/2.1"
    run = Ash.update!(run, %{ask: ask, ref: ref}, action: :park)
    loop = Ash.update!(loop, %{outcome: outcome}, action: :finish)
    %{loop: loop, slot: slot, branch: branch, run: run}
  end

  defp gc(root, args),
    do: File.cd!(root, fn -> capture_io(fn -> Mix.Tasks.Lagrange.Loop.run(["gc" | args]) end) end)

  defp free_at_base!(root, pool, slot) do
    assert Slot.owner(slot) == nil
    assert git!(slot, ["rev-parse", "HEAD"]) == git!(root, ["rev-parse", "main"])
    assert git!(slot, ["branch", "--show-current"]) == ""
    assert {:ok, ^slot} = Slot.take(pool, Ecto.UUID.generate())
  end

  @tag scenario: "coding-loop/FR-587/S1"
  test "a park keeps the changes under the run's ref and returns the slot", %{
    root: root,
    pool: pool
  } do
    {{:ok, :waiting, loop}, _script} =
      run_loop(
        root,
        ["c"],
        [
          %{write: %{"lib/a.ex" => "a"}},
          %{write: %{"lib/b.ex" => "wip", @scr => "evidence"}}
        ],
        slots: pool
      )

    run = Enum.find(runs(loop), &(&1.state == :waiting))
    slot = worktree(loop)
    assert Slot.slot?(slot)

    assert git!(root, ["show", run.ref <> ":lib/b.ex"]) == "wip"
    assert git!(root, ["rev-parse", "--verify", "refs/heads/" <> run.branch]) != ""
    free_at_base!(root, pool, slot)

    assert [event] = events(loop, "slot_returned")
    assert event.data["slot"] == slot
    assert event.data["run"] == String.slice(run.id, 0, 8)
    assert event.data["ref"] == run.ref
  end

  @tag scenario: "coding-loop/FR-449/S2"
  test "gc keeps an ended loop's parked changes under the run's ref and returns its slot", %{
    root: root,
    pool: pool
  } do
    p = parked_in_slot!(root, pool, :failed, "which key?")

    out = gc(root, [])

    assert out =~ "returned slot #{p.slot} detached at main"
    assert git!(root, ["show", p.run.ref <> ":lib/c.ex"]) == "wip"
    assert git!(root, ["rev-parse", "--verify", "refs/heads/" <> p.branch]) != ""
    assert Ash.get!(TaskRun, p.run.id).state == :waiting
    free_at_base!(root, pool, p.slot)
  end

  @tag scenario: "coding-loop/FR-374/S4"
  test "gc lists a parked loop in a slot, keeps its file and frees the slot", %{
    root: root,
    pool: pool
  } do
    p = parked_in_slot!(root, pool, :waiting, "which sku?\nthe rest of the ask")
    short = String.slice(p.run.id, 0, 8)

    out = gc(root, [])

    assert out =~ "parked: run #{short} of loop #{p.loop.id} waits on: which sku? (kept)"
    refute out =~ "the rest of the ask"
    assert git!(root, ["show", p.run.ref <> ":lib/c.ex"]) == "wip"
    assert git!(root, ["rev-parse", "--verify", "refs/heads/" <> p.branch]) != ""
    free_at_base!(root, pool, p.slot)
  end
end
