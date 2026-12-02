# protects: coding-loop/FR-835 a slot is returned only by the loop its owner file names: an answered turn and a gc sweep leave a slot that changed hands as it is and record slot_return_refused
defmodule Lagrange.Loop.SlotReturnOwnerTest do
  use Lagrange.Loop.Case,
    async: false,
    reason: "sets LAGRANGE_LOOP_HOST for the answer's pool"

  alias Lagrange.Loop.{Gc, HostProfile, Runner, Slot}
  alias Lagrange.Loop.Store.{Event, Loop}

  require Ash.Query

  @scr "openspec/changes/c/scr/001-why.md"

  setup %{dir: dir} do
    profile = Path.join(dir, "loop_host.exs")
    File.write!(profile, "[slots: 1]\n")
    LagrangeTestKit.Env.with_env(%{"LAGRANGE_LOOP_HOST" => profile})

    root =
      repo!(dir, %{"c" => %{tasks: tasks(["2.1 Edit `lib/a.ex`", "2.2 Edit `lib/b.ex`"])}},
        config: "[slot_wait_minutes: 1]"
      )

    {:ok, root: root, pool: HostProfile.pool(HostProfile.load!(root))}
  end

  defp loop!(root, changes) do
    Ash.create!(
      Loop,
      %{repo_root: root, changes: changes, base: "main", kind: "code", owner: System.pid()},
      action: :start
    )
  end

  defp refusals(root) do
    Event
    |> Ash.Query.filter(repo_root == ^root and kind == "slot_return_refused")
    |> Ash.read!()
  end

  # Loop A of change `c`, parked on an SCR with its slot returned, and the
  # answer's turn running `during` in the slot the answer took.
  defp parked!(root, pool, during) do
    {{:ok, :waiting, loop}, script} =
      run_loop(
        root,
        ["c"],
        [
          %{write: %{"lib/a.ex" => "a"}},
          %{write: %{"lib/b.ex" => "wip", @scr => "evidence"}},
          %{run: during, write: %{"lib/b.ex" => "b"}}
        ],
        slots: pool
      )

    {loop, Enum.find(runs(loop), &(&1.state == :waiting)), script}
  end

  @tag scenario: "coding-loop/FR-835/S1"
  test "an answered turn does not return a slot that changed hands", %{root: root, pool: pool} do
    b = loop!(root, ["y"])
    test = self()

    # Loop B takes the slot under the answer's turn, as after the stray
    # return of the incident, and leaves a file of its own there.
    during = fn req ->
      File.write!(req.cwd <> ".owner", b.id)
      Slot.hold(req.cwd)
      write!(req.cwd, "lib/other.ex", "other")
      send(test, {:taken, req.cwd, git!(req.cwd, ["branch", "--show-current"])})
    end

    {a, run, script} = parked!(root, pool, during)

    Runner.answer(
      root,
      String.slice(run.id, 0, 8),
      "use the sku",
      agent: ScriptedAgent,
      agent_opts: [script: script],
      check: fn d, _, _, _ -> check(d) end,
      prepare: false,
      slots: pool
    )

    assert_received {:taken, slot, branch}
    assert branch != ""
    assert Slot.owner(slot) == b.id
    assert git!(slot, ["branch", "--show-current"]) == branch
    assert File.read!(Path.join(slot, "lib/other.ex")) == "other"

    assert event = Enum.find(refusals(root), &(&1.data["slot"] == slot))
    assert event.loop_id == a.id
    assert event.data["by"] == a.id
    assert event.data["owner"] == b.id
  end

  @tag scenario: "coding-loop/FR-835/S2"
  test "a sweep does not return a slot taken after its plan", %{root: root, pool: pool} do
    a = loop!(root, ["c"])
    {:ok, slot} = Slot.take(pool, a.id)
    File.rm!(slot <> ".hold")
    :ok = Slot.switch(root, slot, {:create, "loop/c/#{String.slice(a.id, 0, 8)}", "main"})
    a = Ash.update!(a, %{worktree: slot}, action: :place)
    Ash.update!(a, %{outcome: :failed}, action: :finish)

    plan = Gc.plan(root, "main", slots: pool.dir, worktrees: false)
    assert {:slot, slot, "main", a.id} in plan

    b = loop!(root, ["y"])
    Slot.return(slot, "main")
    assert {:ok, ^slot} = Slot.take(pool, b.id)
    b_branch = "loop/y/#{String.slice(b.id, 0, 8)}"
    :ok = Slot.switch(root, slot, {:create, b_branch, "main"})
    write!(slot, "lib/other.ex", "other")
    head = git!(slot, ["rev-parse", "HEAD"])

    %{done: done} = Gc.apply(root, plan)

    refute Enum.any?(done, &(elem(&1, 0) == :slot))
    assert Slot.owner(slot) == b.id
    assert git!(slot, ["branch", "--show-current"]) == b_branch
    assert git!(slot, ["rev-parse", "HEAD"]) == head
    assert File.read!(Path.join(slot, "lib/other.ex")) == "other"
    assert git!(slot, ["status", "--porcelain"]) =~ "lib/other.ex"

    assert [event] = refusals(root)
    assert event.data["by"] == a.id
    assert event.data["owner"] == b.id
  end
end
