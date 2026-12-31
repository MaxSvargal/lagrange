defmodule Lagrange.Loop.AnOpenItemEndsWithItsReasonTest do
  # protects: coding-loop/FR-12295 a run_ended or lapsed-claim item closes once
  # its change was run again, answered, landed or archived, and one change has
  # one open item of each, and an ended loop whose answer runs
  # reads as live, so its failed item closes and a slot wait names it live;
  # coding-loop/FR-12431 the notice of a closed ask ends with the ask's cause.
  # Plain ExUnit: each check drives store rows through the pass that owns them.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Config, HostProfile, Inbox, Invariants, Reap, Silences, Status}
  alias Lagrange.Loop.Store.{Event, Item, Loop, TaskRun}

  defp item!(root, change, key, kind \\ "run_ended") do
    Ash.create!(
      Item,
      %{
        repo_root: root,
        addressee: "orchestrator",
        reason: "r",
        kind: kind,
        change: change,
        key: key
      },
      action: :open
    )
  end

  defp loop!(root, change),
    do:
      Ash.create!(Loop, %{repo_root: root, changes: [change], base: "main", kind: "code"},
        action: :start
      )

  defp event!(root, loop, change, kind, more \\ %{}) do
    Ash.create!(
      Event,
      Map.merge(%{loop_id: loop.id, repo_root: root, change: change, kind: kind}, more),
      action: :record
    )
  end

  defp open(root), do: root |> Inbox.rows() |> Enum.map(& &1.id) |> Enum.sort()

  defp shown(root), do: Status.json(root, HostProfile.load!(root))["loops"]

  # A failed loop of `c` whose parked run the answer process `pid` runs again.
  defp resumed!(root, pid) do
    loop = loop!(root, "c")
    {started, 0} = System.cmd("ps", ["-o", "lstart=", "-p", System.pid()])
    {:ok, host} = :inet.gethostname()

    run =
      Ash.create!(
        TaskRun,
        %{loop_id: loop.id, repo_root: root, change: "c", task: "1.1", branch: "b"},
        action: :start
      )

    loop = Ash.update!(loop, %{outcome: :failed}, action: :finish)
    data = %{"pid" => pid, "started" => String.trim(started), "host" => to_string(host)}
    event!(root, loop, "c", "answered", %{task_run_id: run.id, data: data})
    loop
  end

  @tag scenario: "coding-loop/FR-12295/S1"
  test "an ended run's item closes once its change ran again, was answered or landed", %{dir: dir} do
    root = repo!(dir, %{})
    before = loop!(root, "still")
    event!(root, before, "still", "task_landed")

    kept = [
      item!(root, "still", "run_ended:still"),
      item!(root, "still", "claim_lapsed:still", "question"),
      item!(root, "again", "ask:again", "question")
    ]

    for change <- ~w(again answered landed) do
      item!(root, change, "run_ended:" <> change)
      item!(root, change, "claim_lapsed:" <> change, "question")
    end

    loop!(root, "again")
    for change <- ~w(answered landed), do: event!(root, before, change, change)

    Inbox.clear(root)

    assert open(root) == kept |> Enum.map(& &1.id) |> Enum.sort()
  end

  @tag scenario: "coding-loop/FR-12295/S1"
  test "an archived change keeps no ended run and no lapsed claim", %{dir: dir} do
    root = repo!(dir, %{}, files: %{"openspec/changes/archive/2026-12-01-gone/tasks.md" => ""})
    item!(root, "gone", "run_ended:gone")
    item!(root, "gone", "claim_lapsed:gone", "question")

    Inbox.clear(root)

    assert open(root) == []
  end

  @tag scenario: "coding-loop/FR-12295/S2"
  test "of several open items on one cause the newest stays", %{dir: dir} do
    root = repo!(dir, %{})
    for n <- 1..3, do: item!(root, "c", "run_ended:old-#{n}")
    for n <- 1..3, do: item!(root, "c", "claim_lapsed:c:2026-12-0#{n}", "question")
    ended = item!(root, "c", "run_ended:c")
    lapsed = item!(root, "c", "claim_lapsed:c", "question")

    Inbox.clear(root)

    assert open(root) == Enum.sort([ended.id, lapsed.id])
  end

  @tag scenario: "coding-loop/FR-12431/S3"
  test "a failure and a harness alert end once their change moved on", %{dir: dir} do
    root = repo!(dir, %{})

    items = fn change ->
      [
        item!(root, change, "failed:#{change}:merits", "failed"),
        item!(root, change, "harness:delivery:" <> change, "alert"),
        item!(root, change, "harness:finish:" <> change, "alert")
      ]
    end

    still = items.("still")
    items.("again")
    landed = item!(root, "again", "lane:again", "lane_failed")
    [raised | _] = items.("raised")

    loop = loop!(root, "again")
    loop!(root, "raised")
    Inbox.seen(raised)
    event!(root, loop, "still", "skipped")

    Inbox.clear(root)

    assert open(root) == Enum.sort(Enum.map([landed, raised | still], & &1.id))
  end

  # The notice `Invariants.asks/3` leaves of an ask of `change` whose loop ended.
  defp voided!(root, change, reason) do
    ended = root |> loop!(change) |> Ash.update!(%{outcome: :stopped}, action: :finish)

    ask =
      Inbox.open(root, %{
        kind: "raised",
        addressee: "person",
        change: change,
        reason: reason,
        key: "raised:" <> change,
        data: %{"loop" => ended.id}
      })

    fn ->
      Invariants.asks(root, DateTime.add(ended.finished_at, 3601))
      Enum.find(Inbox.rows(root), &(&1.key == Inbox.void_key(ask.id)))
    end
  end

  @tag scenario: "coding-loop/FR-12431/S4"
  test "a notice of a closed ask ends with the cause of the ask", %{dir: dir} do
    root = repo!(dir, %{}, files: %{"openspec/changes/archive/2026-12-01-gone/tasks.md" => ""})
    moved = "the base main moved and conflicts with branch loop/c/1 in: lib/a.ex"

    limit = fn seconds ->
      at = DateTime.utc_now() |> DateTime.add(seconds) |> DateTime.to_iso8601()

      "limit refused: every agent CLI account the turn may use is held for a usage limit until " <>
        at
    end

    asks =
      for {change, reason} <- [
            {"again", moved},
            {"answered", moved},
            {"gone", moved},
            {"still", moved},
            {"reset", limit.(-60)},
            {"held", limit.(3600)}
          ],
          do: {change, voided!(root, change, reason)}

    # Both happen before the notices open: a notice is an hour younger than the end of its run.
    later = loop!(root, "again")
    event!(root, later, "answered", "answered")

    notices = Map.new(asks, fn {change, notice!} -> {change, notice!.()} end)
    assert Enum.all?(notices, fn {_, item} -> item.kind == "notice" end)

    Inbox.clear(root)

    assert open(root) == Enum.sort([notices["still"].id, notices["held"].id])
    assert Ash.get!(Item, notices["again"].id).closed_as == "cleared"
  end

  @tag scenario: "coding-loop/FR-12295/S3"
  test "an ended loop whose answer runs reads as live and its failed item closes", %{dir: dir} do
    root = repo!(dir, %{"c" => planned("status: approved\n")})
    loop = resumed!(root, System.pid())
    item!(root, "c", "failed:c:merits", "failed")

    assert loop.id in Reap.answering([loop.id])
    assert [%{"outcome" => nil}] = shown(root)

    tick(root)
    assert for(i <- Inbox.items(root), i.kind == "failed", do: i) == []
  end

  @tag scenario: "coding-loop/FR-12295/S4"
  test "a dead answer leaves its loop failed", %{dir: dir} do
    root = repo!(dir, %{"c" => planned("status: approved\n")})
    {pid, 0} = System.cmd("sh", ["-c", "echo $$"])
    loop = resumed!(root, String.trim(pid))

    assert Reap.answering([loop.id]) == MapSet.new()
    assert [%{"outcome" => :failed}] = shown(root)
  end

  @tag scenario: "coding-loop/FR-12295/S5"
  test "a slot wait names an answered holder live", %{dir: dir} do
    root = repo!(dir, %{}, config: "[health: [slot_wait_minutes: 30]]")
    holder = resumed!(root, System.pid())
    waiter = loop!(root, "w")

    wait =
      event!(root, waiter, "w", "slot_waiting", %{
        data: %{
          "pool" => "/srv/_loop/slots/repo-1234",
          "size" => 1,
          "holders" => [%{"loop" => holder.id, "changes" => ["c"]}],
          "changes" => ["w"]
        }
      })

    Silences.slot_wait(
      root,
      %{
        live: [%{loop: waiter, changes: ["w"], holds: false}],
        now: DateTime.add(wait.inserted_at, 31 * 60)
      },
      Config.load(root)
    )

    assert [item] = for(i <- Inbox.items(root), i.kind == "slot_wait", do: i)
    assert item.reason =~ "(live)"
    refute item.reason =~ "(not live)"
  end

  @tag scenario: "coding-loop/FR-12295/S7"
  test "a claim made again closes its lapse, and no other change's", %{dir: dir} do
    root = repo!(dir, %{})
    item!(root, "c", Inbox.lapse_key("c"), "question")
    other = item!(root, "d", Inbox.lapse_key("d"), "question")

    assert Inbox.reclaimed(root, ["c"]) == 1
    assert open(root) == [other.id]
  end
end
