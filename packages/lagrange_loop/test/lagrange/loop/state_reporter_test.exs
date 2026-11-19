# protects: observability/FR-022 a loop host reports its changes, waits, runs and land queue as state
defmodule Lagrange.Loop.StateReporterTest do
  use Lagrange.Loop.Case, async: true

  alias Gatehouse.OpenSpec.Land, as: Queue
  alias Lagrange.Loop.StateReporter
  alias Lagrange.Loop.Store.Hold

  defp report(root), do: StateReporter.report(root, seat: fn -> [] end, slots: fn -> 4 end)

  defp rows(root, subject) do
    for %{"kind" => "state", "subject" => ^subject} = row <-
          Gatehouse.Events.read(root, with_test: true),
        do: row["data"]
  end

  defp history(rows) do
    rows
    |> Enum.map(& &1["status"])
    |> Enum.chunk_every(2, 1, :discard)
    |> Enum.count(fn [a, b] -> a != b end)
  end

  defp repo_name(root), do: Gatehouse.Events.context(root)["repo"]

  defp fixture(dir, changes) do
    repo!(
      dir,
      for(
        name <- changes,
        into: %{},
        do: {name, %{tasks: "- [ ] 1.1 Do it {tokens: 2000}\n", meta: "status: approved\n"}}
      )
    )
  end

  test "a change moving to in-progress is one state change {#observability/FR-022/S1}", %{
    dir: dir
  } do
    root = fixture(dir, ["c1"])
    report(root)

    write!(
      root,
      "openspec/changes/c1/.openspec.yaml",
      "schema: lagrange\nblast_radius: coupled\nstatus: in-progress\n"
    )

    git!(root, ["commit", "-q", "-am", "claim c1"])
    report(root)
    report(root)

    rows = rows(root, "openspec.change/#{repo_name(root)}/c1")
    assert List.last(rows)["status"] == "in-progress"
    assert hd(rows)["status"] == "approved"
    assert history(rows) == 1
    assert length(rows) == 2
    assert List.last(rows)["ticked"] == 0 and List.last(rows)["total"] == 1
    assert List.last(rows)["estimate"] == 2000
  end

  test "a lifted hold is reported closed once {#observability/FR-022/S2}", %{dir: dir} do
    root = fixture(dir, ["c2"])

    hold =
      Ash.create!(
        Hold,
        %{repo_root: root, target: "change:c2", reason: "wait", by: "person", lifts: "resume"},
        action: :place
      )

    report(root)
    Ash.update!(hold, %{lifted_by: "person"}, action: :lift)
    report(root)
    report(root)
    report(root)

    rows = rows(root, "loop.hold/#{hold.id}")
    assert Enum.map(rows, & &1["status"]) == ["open", "closed"]
    assert history(rows) == 1
    repo = root |> repo_name() |> Path.basename()
    assert %{"repo" => ^repo, "lifts" => "resume", "addressee" => "person"} = hd(rows)
    assert [%{"slots" => 4}] = rows(root, "loop.slots/#{repo}")
  end

  test "the lander's step is reported with its start {#observability/FR-022/S3}", %{dir: dir} do
    root = fixture(dir, ["c3"])

    for branch <- ["land/a", "land/b"] do
      git!(root, ["branch", branch])
      {:ok, _} = Queue.enqueue(root, branch, lane: root)
    end

    lock_dir = Gatehouse.OpenSpec.Land.Store.dir(root)
    File.mkdir_p!(lock_dir)

    lock = %{
      "pid" => System.pid(),
      "started" => Gatehouse.OpenSpec.Land.Lock.started(System.pid()),
      "branch" => "land/a",
      "step" => "prepush",
      "heartbeat" => "2026-11-19T10:00:00Z"
    }

    File.write!(Path.join(lock_dir, "lander.json"), JSON.encode!(lock))
    report(root)

    repo = repo_name(root)
    assert [a] = rows(root, "land.entry/#{repo}/land/a")
    assert a["position"] == 1 and a["step"] == "prepush"
    assert a["step_at"] == "2026-11-19T10:00:00Z"
    assert [b] = rows(root, "land.entry/#{repo}/land/b")
    assert b["position"] == 2 and b["step"] == nil
  end
end
