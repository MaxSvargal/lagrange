defmodule Gatehouse.OpenSpec.RateTest do
  # protects: every landed task, from a lane or the loop, counts toward its stream's delivery rate (verification/FR-1419)
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.HistoryFixture
  import Gatehouse.OpenSpec.TreeFixture, only: [put: 3]

  alias Gatehouse.OpenSpec.Metrics.History
  alias Gatehouse.OpenSpec.Rate

  @now ~U[2026-12-01 00:00:00Z]

  defp meta(root, dir, stream, status),
    do:
      put(
        root,
        "openspec/changes/#{dir}/.openspec.yaml",
        "status: #{status}\nstream: #{stream}\n"
      )

  defp tasks(root, dir, ids, ticked) do
    body =
      for id <- ids, into: "## 1. Work\n\n" do
        "- [#{if id in ticked, do: "x", else: " "}] #{id} Task #{id}\n"
      end

    put(root, "openspec/changes/#{dir}/tasks.md", body)
  end

  defp tick!(root, change, ids, ticked, day, dir \\ nil) do
    tasks(root, dir || change, ids, ticked)
    task = List.last(ticked)

    commit!(
      root,
      "Tick #{task}\n\nChange: #{change}\nTask: #{task}",
      "2026-11-#{day}T10:00:00Z"
    )
  end

  defp figures(root, events \\ [], opts \\ []) do
    {:ok, history} = History.read(root, "main")
    changes = Rate.changes(root)
    trailers = Rate.trailers(root, "main")

    Rate.figures(
      %{history: history, events: events, changes: changes, trailers: trailers},
      [now: @now] ++ opts
    )
  end

  defp turn(change, task),
    do: %{"kind" => "loop_turn", "change" => change, "task" => task, "data" => %{}}

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @tag subject: "verification/FR-1419/S1"
  test "lane and loop ticks count alike", %{tmp_dir: dir} do
    root = Path.join(dir, "repo")
    File.mkdir_p!(root)
    repo!(root, "2026-10-01T00:00:00Z")
    ids = ~w(1.1 1.2 1.3 1.4 1.5 1.6)
    meta(root, "a", "gates", "approved")
    meta(root, "b", "loop", "approved")
    tasks(root, "a", ids, [])
    tasks(root, "b", ~w(1.1), [])
    commit!(root, "Open changes", "2026-11-10T00:00:00Z")

    for n <- 1..5, do: tick!(root, "a", ids, Enum.take(ids, n), 10 + n)
    tick!(root, "b", ~w(1.1), ~w(1.1), 20)

    events = [turn("a", "1.4"), turn("a", "1.5"), turn("zzz", "1.1")]
    %{streams: streams} = figures(root, events)

    assert streams["gates"].tasks == 5
    assert streams["loop"].tasks == 1
    assert streams["gates"].loop_turns == 2
    assert streams["gates"].open == 1
    assert streams["loop"].open == 0
    assert streams["loop"].thin
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @tag subject: "verification/FR-1419/S2"
  test "an archived change keeps its stream", %{tmp_dir: dir} do
    root = Path.join(dir, "repo")
    File.mkdir_p!(root)
    repo!(root, "2026-10-01T00:00:00Z")
    ids = ~w(1.1 1.2 1.3)
    meta(root, "c", "runtime", "approved")
    tasks(root, "c", ids, [])
    commit!(root, "Open c", "2026-11-10T00:00:00Z")
    tick!(root, "c", ids, ~w(1.1), 12)
    tick!(root, "c", ids, ~w(1.1 1.2), 13)

    File.mkdir_p!(Path.join(root, "openspec/changes/archive"))
    git!(root, ~w(mv openspec/changes/c openspec/changes/archive/2026-11-20-c))
    commit!(root, "Archive c", "2026-11-20T10:00:00Z")

    %{streams: streams} = figures(root)

    assert streams["runtime"].tasks == 2
    assert streams["runtime"].open == 0
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @tag subject: "verification/FR-1419/S3"
  test "a thin stream and a reverted tick", %{tmp_dir: dir} do
    root = Path.join(dir, "repo")
    File.mkdir_p!(root)
    repo!(root, "2026-10-01T00:00:00Z")
    ids = ~w(1.1 1.2 1.3 1.4)
    meta(root, "d", "accounts", "approved")
    tasks(root, "d", ids, [])
    commit!(root, "Open d", "2026-11-10T00:00:00Z")
    for n <- 1..3, do: tick!(root, "d", ids, Enum.take(ids, n), 10 + n)
    sha = tick!(root, "d", ids, ids, 14)
    revert!(root, sha, "2026-11-15T10:00:00Z") |> then(fn _ -> :ok end)

    %{streams: streams} = figures(root)

    assert streams["accounts"].tasks == 3
    assert streams["accounts"].thin
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @tag subject: "verification/FR-1419/S1"
  test "weekly counts, spread and ticks without a trailer", %{tmp_dir: dir} do
    root = Path.join(dir, "repo")
    File.mkdir_p!(root)
    repo!(root, "2026-10-01T00:00:00Z")
    ids = ~w(1.1 1.2 1.3 1.4)
    meta(root, "e", "gates", "approved")
    tasks(root, "e", ids, [])
    commit!(root, "Open e", "2026-11-01T00:00:00Z")
    tick!(root, "e", ids, ~w(1.1), 5)
    tick!(root, "e", ids, ~w(1.1 1.2), 6)
    tasks(root, "e", ids, ~w(1.1 1.2 1.3))
    commit!(root, "Tick without trailer", "2026-11-25T10:00:00Z")

    result = figures(root)

    assert result.untrailered == 1
    assert result.streams["gates"].weekly == [2, 0, 0, 1]
    assert result.streams["gates"].median == 0.5
  end
end
