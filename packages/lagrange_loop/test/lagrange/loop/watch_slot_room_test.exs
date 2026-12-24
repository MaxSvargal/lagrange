# protects: coding-loop/FR-588 toward the machine's limit the watch counts only live loops that hold a worktree, lists the loops waiting for a slot apart in its decision and in status, and starts no code loop while the pool has no free slot, naming the parked and running holders
defmodule Lagrange.Loop.WatchSlotRoomTest do
  use Lagrange.Loop.Case,
    async: false,
    reason:
      "sets LAGRANGE_LOOP_HOST and the turns limit, and the watch tick reads the :lagrange_loop application env other tests set"

  alias Lagrange.Loop.{Decide, HostProfile, Limits, MainRepair, Slot, Status, Watch}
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
    pool = %{pool | size: 3}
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

  # guards: coding-loop/FR-1505 a tick that starts nothing because a loop that
  # ended while the tick ran still counts as a holder of its slot.
  test "a slot whose loop ends during the tick starts a change in that tick", %{
    root: root,
    pool: pool
  } do
    ended = holder!(root, pool, "x")

    # The tick returned the slots of ended loops before this reading.
    ends = fn ->
      Ash.update!(ended, %{outcome: :failed}, action: :finish)
      File.write!(ended.worktree <> ".hold", "999999 gone")
      0.0
    end

    tick(root, slots: %{pool | size: 1}, host_load: ends)

    assert_received {:started, "code", ["c"], _}
  end

  @tag scenario: "coding-loop/FR-10473/S1"
  test "a free slot a live loop still waits for starts no other loop", %{root: root, pool: pool} do
    holder!(root, pool, "x")
    loop!(root, "y")

    decision = tick(root, slots: pool)

    refute_received {:started, "code", _, _}
    assert [{"c", reason}] = decision.waiting
    assert reason =~ "no free slot of #{pool.dir}"
    assert reason =~ "1 due to a waiting start"
  end

  # An ended loop's run whose answer is recorded.
  defp answered!(root, change) do
    loop = loop!(root, change)

    run =
      Ash.create!(
        TaskRun,
        %{loop_id: loop.id, repo_root: root, change: change, task: "1.1", branch: "loop/a/1"},
        action: :start
      )

    run = Ash.update!(run, %{ask: "which sku?", ref: "refs/loop/a/1.1"}, action: :park)
    Ash.update!(loop, %{outcome: :waiting}, action: :finish)
    {:ok, :decided, _} = Decide.decide(root, {:run, run.id}, "a", person: "ann", surface: "cli")
    run
  end

  @tag scenario: "coding-loop/FR-10473/S2"
  test "an answer takes the free slot before a new loop, and none in a full pool", %{
    root: root,
    pool: pool
  } do
    holder!(root, pool, "x")
    answered!(root, "a")

    tick(root, slots: %{pool | size: 1})
    refute_received {:started, _, _, _}

    tick(root, slots: pool)
    assert_received {:started, "deliver", ["a"], _}
    refute_received {:started, "code", _, _}
  end

  test "a due answer past the share of deliveries keeps its room from a new loop", %{
    root: root,
    profile: profile,
    pool: pool
  } do
    Limits.set_turns(2)
    answered!(root, "a")
    answered!(root, "b")

    tick(root, profile: %{profile | answers: 1}, slots: %{pool | size: 4})

    assert_received {:started, "deliver", ["a"], _}
    refute_received {:started, _, _, _}
  end

  @tag scenario: "coding-loop/FR-10473/S3"
  test "a repair of main waits for a full pool and gets the next free slot", %{
    root: root,
    pool: pool,
    dir: dir
  } do
    mirror = Path.join(dir, "mirror.git")
    git!(dir, ["init", "-b", "main", "-q", "--bare", mirror])
    git!(root, ["remote", "add", "origin", mirror])
    git!(root, ["push", "-q", "origin", "main"])
    File.write!(Path.join(mirror, "lagrange-green-failed"), "abc1234def\t/srv/x.log\n")
    holder!(root, pool, "x")
    held = holder!(root, pool, "y")

    tick(root, slots: pool)
    refute_received {:started, _, _, _}
    assert [%{reason: reason}] = MainRepair.items(root)
    assert reason =~ "the repair waits for a slot: no free slot"

    Slot.return(held.worktree, "main")
    Ash.update!(held, %{outcome: :converged}, action: :finish)
    tick(root, slots: pool)
    assert_received {:started, "repair", ["repair-main-" <> _], _}
    refute_received {:started, "code", _, _}
  end
end
