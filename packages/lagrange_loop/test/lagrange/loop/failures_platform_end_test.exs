defmodule Lagrange.Loop.FailuresPlatformEndTest do
  # protects: coding-loop/FR-12496 a loop that the runner, a hold, a dependency, a
  # moved base, a newer loop or the host ended starts again by itself and asks
  # nobody; a failure of the change's own work still asks once.
  @moduledoc """
  On 2026-12-31 the loop database held 113 open items "its loop failed
  (merits); recommended: an SCR or a task edit". Their recorded errors, the
  tables below, were nearly all ends the platform caused.
  """
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Failures, Inbox, Limits, Retention}
  alias Lagrange.Loop.Store.{Event, Loop, TaskRun}

  # Withdrawals as stored before the runner marked its own.
  @withdrawn [
    "done on main at 1234567",
    "retried: a probe session was accepted; the runner starts the refused turn again",
    "retried on a moved base",
    "retried after its backoff",
    "it waited with no recorded ask for over 24 h",
    "it waited with no ask after its loop ended",
    "held by its dependency x, which has not landed",
    "held by its marker at main: waits for the stand",
    "behind the hold of 1.1",
    "the hold change:x is read again: lib/a.ex moved on the base",
    "the hold change:x lifted",
    "its loop ended; re-run on current main",
    "its loop was superseded by loop 0a1b2c3d",
    "settled: c is no longer an open change on the base 1234567",
    "settled: task 1.1 is no longer a task of c on the base 1234567",
    "settled: task 1.1 of c is ticked on the base 1234567",
    "settled: task 1.1 is already committed at 1234567 on loop/c-1"
  ]

  @hosts [
    ~s|** (File.Error) could not write to file "/srv/loops/slot/a.ex": permission denied|,
    ~s|could not remove files and directories recursively from "/srv/x": permission denied|,
    "** (MatchError) no match of right hand side value: {:error, \"git reset timed out after 120 s\"}",
    "fatal: not a git repository: /srv/loops/slot/.git/worktrees/1"
  ]

  @own [
    {"crashed", %{"class" => "change", "error" => "** (KeyError) key :lot not found"}},
    {"verdict", %{"verdict" => "stalled", "reason" => "the turn moved no line"}},
    {"verdict", %{"verdict" => "refused", "reason" => "the task is not in the contract"}},
    {"skipped", %{"withdrawn" => "r", "reason" => "settled: the task cannot be built as written"}}
  ]

  # The roots of one test share the machine's limit.
  setup do
    Limits.set_turns(50)
  end

  defp root!(dir, changes \\ ["c"], config \\ "[]"),
    do:
      repo!(
        dir,
        Map.new(
          changes,
          &{&1, planned("status: approved\n", %{tasks: tasks(["1.1 First", "1.2 Second"])})}
        ),
        config: config
      )

  # A code loop of `change`, the one a tick started or a new one, that passed
  # its boot and ended failed after `events`.
  defp failed!(root, events, change \\ "c") do
    live =
      Loop
      |> Ash.read!()
      |> Enum.find(&(&1.repo_root == root and &1.changes == [change] and &1.outcome == nil))

    loop =
      live ||
        Ash.create!(
          Loop,
          %{
            repo_root: root,
            changes: [change],
            base: "main",
            kind: "code",
            commit: git!(root, ["rev-parse", "HEAD"])
          },
          action: :start
        )

    for {kind, data} <- events do
      Ash.create!(
        Event,
        %{loop_id: loop.id, repo_root: root, change: change, kind: kind, data: data},
        action: :record
      )
    end

    loop
    |> Ash.update!(%{phase: :turn, phase_at: DateTime.utc_now()}, action: :phase)
    |> Ash.update!(%{outcome: :failed}, action: :finish)
  end

  defp withdrawal(reason), do: {"skipped", %{"withdrawn" => "r", "reason" => reason}}

  defp items(root), do: for(i <- Inbox.items(root), i.kind == "failed", do: i)

  defp later(loop, minutes), do: DateTime.add(loop.inserted_at, minutes * 60)

  # The item an earlier tick filed for `c` under the old reading.
  defp parked!(root) do
    reason = "its loop failed (merits); recommended: an SCR or a task edit for c"

    Inbox.alert(root, nil, %{
      kind: "failed",
      addressee: "orchestrator",
      change: "c",
      key: "failed:c:merits",
      reason: reason
    })

    assert [%{key: "failed:c:merits"}] = items(root)
  end

  @tag scenario: "coding-loop/FR-12496/S1"
  test "a loop the platform ended starts again and its open item closes", %{dir: dir} do
    for {reason, n} <- Enum.with_index(@withdrawn) do
      root = root!(Path.join(dir, "w#{n}"))
      parked!(root)
      ended = {"loop_ended", %{"outcome" => "failed", "exit" => 1}}
      loop = failed!(root, [withdrawal(reason), ended])

      assert loop |> events() |> Failures.class() == "transient", reason
      assert tick(root).start == [["c"]], reason
      assert items(root) == [], reason
    end
  end

  @tag scenario: "coding-loop/FR-12496/S1"
  test "an end of the loop itself by the platform starts the change again", %{dir: dir} do
    for {{kind, data}, n} <-
          Enum.with_index([
            {"reaped", %{"to" => "failed", "reason" => "its answer process is gone"}},
            {"duplicate", %{"reason" => "it ran beside the loop that holds its change"}},
            {"delivery_failed", %{"reason" => "its run was left running by delivery 1"}}
          ]) do
      root = root!(Path.join(dir, "e#{n}"))
      failed!(root, [{kind, data}])
      assert tick(root).start == [["c"]], kind
      assert items(root) == [], kind
    end
  end

  @tag scenario: "coding-loop/FR-12496/S1"
  test "a crash on the host stored as one of the change is not its work", %{dir: dir} do
    for {error, n} <- Enum.with_index(@hosts) do
      root = root!(Path.join(dir, "h#{n}"))
      parked!(root)
      loop = failed!(root, [{"crashed", %{"class" => "change", "error" => error}}])

      assert loop |> events() |> Failures.class() == "transient", error
      tick(root)
      assert items(root) == [], error
    end
  end

  @tag scenario: "coding-loop/FR-12496/S1"
  test "a change held by its dependency waits for it with no item", %{dir: dir} do
    root =
      repo!(dir, %{
        "c" => planned("status: approved\ndepends_on: [x]\n", %{tasks: tasks(["1.1 First"])}),
        "x" => planned("status: draft\n", %{tasks: tasks(["1.1 First"])})
      })

    parked!(root)
    failed!(root, [withdrawal("held by its dependency x, which has not landed")])

    decision = tick(root)
    assert decision.start == []
    assert {"c", wait} = List.keyfind(decision.waiting, "c", 0)
    assert wait =~ "x"
    assert items(root) == []
  end

  @tag scenario: "coding-loop/FR-12496/S1"
  test "a withdrawal the watch makes is its own whatever its reason reads", %{dir: dir} do
    root = root!(dir)
    commit = git!(root, ["rev-parse", "HEAD"])
    attrs = %{repo_root: root, changes: ["c"], base: "main", kind: "code", commit: commit}
    loop = Ash.create!(Loop, attrs, action: :start)

    TaskRun
    |> Ash.create!(
      %{loop_id: loop.id, repo_root: root, change: "c", task: "1.1", branch: "loop/c"},
      action: :start
    )
    |> Ash.update!(%{}, action: :park)

    Ash.update!(loop, %{outcome: :waiting}, action: :finish)
    assert [_run] = Inbox.withdraw_askless(root, 3600, later(loop, 120))

    assert [%{data: %{"withdrawn" => _} = data} = event] = events(loop, "skipped")
    assert Failures.class([%{event | data: %{data | "reason" => "a new one"}}]) == "transient"
    assert tick(root).start == [["c"]]
    assert items(root) == []
  end

  @tag scenario: "coding-loop/FR-12496/S2"
  test "a failure of the change itself asks once and does not start", %{dir: dir} do
    for {{kind, data} = event, n} <- Enum.with_index(@own) do
      root = root!(Path.join(dir, "o#{n}"))
      # A withdrawal by the platform beside it does not hide it.
      loop = failed!(root, [event, withdrawal("done on main at 1234567")])

      assert loop |> events() |> Failures.class() == "merits", inspect({kind, data})
      for _ <- 1..2, do: assert(tick(root).start == [], inspect({kind, data}))
      assert [%{key: "failed:c:merits"}] = items(root)
    end
  end

  @tag scenario: "coding-loop/FR-12496/S3"
  test "a loop with no recorded cause starts once, then is a platform fault", %{dir: dir} do
    root = root!(dir)
    parked!(root)
    first = failed!(root, [])

    assert tick(root, now: later(first, 5)).start == []
    assert items(root) == []
    assert tick(root, now: later(first, 11)).start == [["c"]]

    # A run that ended with its loop alone says no cause either.
    second = failed!(root, [{"loop_ended", %{"outcome" => "failed", "exit" => 1}}])

    for _ <- 1..2 do
      assert tick(root, now: later(second, 61)).start == []
      assert [item] = items(root)
      assert item.key == "failed:c:unrecorded"
      assert item.addressee == "orchestrator"
      assert item.reason =~ "a platform fault"
      assert item.reason =~ String.slice(second.id, 0, 8)
      assert item.reason =~ "no cause recorded"
      refute item.reason =~ "SCR"
    end
  end

  @tag scenario: "coding-loop/FR-12496/S4"
  test "one tick starts at most the free turns of the limit", %{dir: dir} do
    changes = for n <- 1..5, do: "c#{n}"
    root = root!(dir, changes)
    for c <- changes, do: failed!(root, [withdrawal("retried on a moved base")], c)
    Limits.set_turns(2)

    decision = tick(root)
    assert length(decision.start) == 2
    assert length(decision.waiting) == 3
    assert items(root) == []
    # Those two hold their turns, so the next tick adds none.
    assert tick(root).start == []
  end

  @tag scenario: "coding-loop/FR-12496/S4"
  test "a change the platform keeps ending stops after its retries", %{dir: dir} do
    root = root!(dir, ["c"], "[health: [failed_retries: 2]]")
    for _ <- 1..2, do: failed!(root, [withdrawal("retried on a moved base")])
    assert tick(root).start == [["c"]]

    failed!(root, [withdrawal("retried on a moved base")])
    assert tick(root).start == []
    assert [%{key: "failed:c:transient", addressee: "orchestrator"}] = items(root)
  end

  @tag scenario: "coding-loop/FR-12496/S5"
  test "a failed loop keeps its cause past the window until the change converges", %{dir: dir} do
    root = root!(dir)
    now = DateTime.add(DateTime.utc_now(), 20 * 86_400)
    loop = failed!(root, [withdrawal("done on main at 1234567"), {"turn", %{}}])
    orphan = failed!(root, [{"orphaned", %{"reason" => "gc: its owner is gone"}}], "d")

    assert Retention.prune(root, now) == :pruned
    assert [%{kind: "skipped"}] = events(loop)
    assert [%{kind: "orphaned"}] = events(orphan)

    Loop
    |> Ash.create!(%{repo_root: root, changes: ["c"], base: "main", kind: "code"}, action: :start)
    |> Ash.update!(%{outcome: :converged}, action: :finish)

    assert Retention.prune(root, DateTime.add(now, 86_400)) == :pruned
    assert events(loop) == []
    assert [%{kind: "orphaned"}] = events(orphan)
  end
end
