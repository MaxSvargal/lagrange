defmodule Lagrange.Loop.StewardMachineRetryTest do
  # protects: coding-loop/FR-2062, a run parked on its host's disk or load is started
  # again once that check passes on the host its loop runs on now, and a wait counts as
  # no try; a run parked on its slot starts on a slot the runner rebuilt.
  use Lagrange.Loop.Case, async: true

  require Ash.Query

  alias Lagrange.Loop.{Delivery, Inbox, Slot, Worktree}
  alias Lagrange.Loop.Store.{Event, Lease, Loop, LoopMove, TaskRun}

  @one %{"c" => planned("status: approved\n", %{tasks: tasks(["1.1 First", "2.1 Second"])})}

  # A run of `c` parked with `kind`, its loop ended unless `outcome` is nil. A waiting
  # loop keeps its lease, so an earlier one ends first.
  defp parked!(root, kind, outcome \\ :waiting) do
    commit = git!(root, ["rev-parse", "HEAD"])

    for lease <- Lease |> Ash.Query.filter(repo_root == ^root) |> Ash.read!(),
        do: LoopMove.finish(Ash.get!(Loop, lease.loop_id), :failed)

    loop =
      Ash.create!(
        Loop,
        %{repo_root: root, changes: ["c"], base: "main", kind: "code", commit: commit},
        action: :start
      )

    branch = Worktree.branch("c", String.slice(loop.id, 0, 8))
    git!(root, ["branch", branch, commit])
    if outcome, do: LoopMove.finish(loop, outcome)

    TaskRun
    |> Ash.create!(
      %{loop_id: loop.id, repo_root: root, change: "c", task: "1.1", branch: branch},
      action: :start
    )
    |> Ash.update!(%{ask: "blocked: task 1.1: no room", kind: kind}, action: :park)
  end

  defp tries(root) do
    Event
    |> Ash.Query.filter(repo_root == ^root and kind in ["skipped", "answered"])
    |> Ash.count!()
  end

  defp waits(decision), do: decision.waiting |> List.keyfind("c", 0) |> elem(1)
  defp load(n), do: [load_reader: fn -> %{load: n, cores: 1, proof: false} end]

  @tag scenario: "coding-loop/FR-2062/S1"
  test "a full disk waits, then retries once space is back", %{dir: dir} do
    root = repo!(dir, @one)
    run = parked!(root, "disk_floor")

    Gatehouse.Config.put_scoped(:disk_free_bytes, 0)

    for _pass <- 1..3 do
      decision = tick(root, load(0.0))
      assert decision.start == []
      assert waits(decision) =~ "waiting: disk_floor: "
      assert tries(root) == 0
    end

    Gatehouse.Config.put_scoped(:disk_free_bytes, 1_000_000_000_000)

    assert tick(root, load(0.0)).start == [["c"]]
    assert tries(root) == 1
    assert %{state: :failed} = Ash.get!(TaskRun, run.id)
  end

  @tag scenario: "coding-loop/FR-2062/S2"
  test "a load park is read on the host the loop runs on now", %{dir: dir} do
    root = repo!(dir, @one)
    parked!(root, "host_load")

    busy = tick(root, load(50.0))
    assert busy.start == []
    assert waits(busy) =~ "waiting: host_load: the host's one-minute load is 50.0"

    assert tick(root, load(0.5)).start == [["c"]]
  end

  @tag scenario: "coding-loop/FR-2062/S1"
  test "a live loop's run waits on its check and resumes once it passes", %{dir: dir} do
    root = repo!(dir, @one)
    run = parked!(root, "host_load", nil)
    start = [start: fn _, _, _ -> :ok end]

    tick(root, load(50.0) ++ start)
    assert Delivery.recorded(root) == []

    tick(root, load(0.5) ++ start)
    assert [{%{id: id}, %{decision: "resume"}}] = Delivery.recorded(root)
    assert id == run.id
  end

  @tag scenario: "coding-loop/FR-2062/S1"
  test "a slot park starts again at once and is spent after its tries", %{dir: dir} do
    root = repo!(dir, @one)

    for _try <- 1..2 do
      parked!(root, "slot_owner")
      assert tick(root, load(0.0)).start == [["c"]]
    end

    parked!(root, "slot_owner")
    assert tick(root, load(0.0)).start == []

    assert [%{key: "machine:slot_owner", addressee: "orchestrator"}] =
             Enum.filter(Inbox.items(root), &(&1.kind == "alert"))
  end

  @tag scenario: "coding-loop/FR-2062/S1"
  test "the slot is given back to the run's account", %{dir: dir} do
    beam = Path.join(dir, "_build/test/lib/app/ebin/app.beam")
    File.mkdir_p!(Path.dirname(beam))
    File.write!(beam, "x")

    assert Slot.own(dir) == :ok
    assert File.exists?(beam)
    assert Slot.own(dir, "4242") == :ok
    refute File.exists?(beam)
  end
end
