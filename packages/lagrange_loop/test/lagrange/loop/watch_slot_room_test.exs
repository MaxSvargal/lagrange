# protects: coding-loop/FR-588 toward the machine's limit the watch counts only live loops that hold a worktree, lists the loops waiting for a slot apart in its decision and in status, and starts no code loop while the pool has no free slot, naming the parked and running holders
defmodule Lagrange.Loop.WatchSlotRoomTest do
  use Lagrange.Loop.Case,
    async: false,
    reason:
      "sets LAGRANGE_LOOP_HOST and the turns limit, and the watch tick reads the :lagrange_loop application env other tests set"

  alias Lagrange.Loop.{HostProfile, Limits, Slot, Status, Watch}
  alias Lagrange.Loop.Store.{Loop, TaskRun}

  setup %{dir: dir} do
    file = Path.join(dir, "loop_host.exs")
    File.write!(file, "[slots: 2]\n")
    LagrangeTestKit.Env.with_env(%{"LAGRANGE_LOOP_HOST" => file})

    root =
      repo!(dir, %{
        "c" =>
          planned("status: approved\n", %{tasks: tasks(["1.1 Edit `lib/c.ex` {tokens: 1000}"])})
      })

    profile = HostProfile.load!(root)
    {:ok, root: root, profile: profile, pool: HostProfile.pool(profile)}
  end

  defp loop!(root, change),
    do:
      Ash.create!(
        Loop,
        %{repo_root: root, changes: [change], base: "main", kind: "code", owner: System.pid()},
        action: :start
      )

  # A live loop in a slot of `pool`, its path recorded as `place` records it.
  defp holder!(root, pool, change) do
    loop = loop!(root, change)
    {:ok, slot} = Slot.take(pool, loop.id)
    Ash.update!(loop, %{worktree: slot}, action: :place)
  end

  # A loop that ended parked on an ask with its slot still held.
  defp parked!(root, pool, change) do
    loop = holder!(root, pool, change)

    run =
      Ash.create!(
        TaskRun,
        %{loop_id: loop.id, repo_root: root, change: change, task: "1.1", branch: "loop/x/1"},
        action: :start
      )

    Ash.update!(run, %{ask: "which sku?", ref: "refs/loop/x/1.1"}, action: :park)
    Ash.update!(loop, %{outcome: :waiting}, action: :finish)
  end

  defp row(id) do
    %{
      id: id,
      status: "approved",
      planned: true,
      plan_ready: false,
      open: [],
      dangling: [],
      priority: nil,
      locks: [],
      apps: [],
      tasks: 1,
      specs: true
    }
  end

  defp short(id), do: String.slice(id, 0, 8)

  @tag scenario: "coding-loop/FR-588/S1"
  test "a loop waiting for a slot does not fill the limit and is listed apart", %{
    root: root,
    profile: profile,
    pool: pool
  } do
    Limits.set_turns(2)
    holder!(root, pool, "x")
    waiter = loop!(root, "y")

    decision = tick(root, slots: pool)

    assert_received {:started, "code", ["c"], _}
    assert decision.slot_waiting == [{short(waiter.id), ["y"]}]
    assert Watch.summary(decision) =~ "waiting for a slot: loop #{short(waiter.id)} y"
    assert Status.report(root, profile) =~ "loop #{short(waiter.id)} y: waiting for a slot"
  end

  @tag scenario: "coding-loop/FR-588/S2"
  test "a full pool starts nothing and names its parked and running holders", %{
    root: root,
    pool: pool
  } do
    parked = parked!(root, pool, "x")
    holder!(root, pool, "y")

    ctx = %{
      paused: nil,
      limit: 8,
      live: Watch.live(root, pool),
      others: %{},
      slots: Watch.slots(pool),
      plan_approval: :auto,
      line_tasks: 0,
      followups: MapSet.new(),
      followups_max: 10,
      ran: MapSet.new(),
      planning: MapSet.new()
    }

    decision = Watch.decide([row("c")], ctx)

    assert decision.start == []
    assert [{"c", reason}] = decision.waiting

    assert reason ==
             "no free slot of #{pool.dir}: 1 held by parked loops (#{short(parked.id)}), " <>
               "1 by running loops"
  end
end
