# protects: observability/FR-042 a land entry closes with the outcome the land queue recorded for it
defmodule Lagrange.Loop.StateReporterLandTest do
  use Lagrange.Loop.Case, async: true

  alias Gatehouse.OpenSpec.Land, as: Queue
  alias Gatehouse.OpenSpec.Land.Store
  alias Lagrange.Loop.StateReporter

  defp report(root),
    do:
      StateReporter.report(root,
        seat: fn -> [] end,
        slots: fn -> 4 end,
        tickets: fn -> [] end,
        host: "h1"
      )

  defp rows(root, subject) do
    for %{"kind" => "state", "subject" => ^subject} = row <-
          Gatehouse.Events.read(root, with_test: true),
        do: row["data"]
  end

  defp queued(root, branch) do
    git!(root, ["branch", branch])
    {:ok, _} = Queue.enqueue(root, branch, lane: root)
    report(root)
    [entry] = Store.entries(Store.dir(root))
    entry["queued"]
  end

  defp iso(at), do: at |> DateTime.truncate(:second) |> DateTime.to_iso8601()

  defp later(queued, seconds) do
    {:ok, at, _} = DateTime.from_iso8601(queued)
    iso(DateTime.add(at, seconds))
  end

  @tag scenario: "observability/FR-042/S1"
  test "a landing closes with its own outcome", %{dir: dir} do
    root = repo!(dir, %{})
    dir = Store.dir(root)

    Store.log(dir, %{
      "branch" => "land/a",
      "outcome" => "landed",
      "time" => iso(DateTime.add(DateTime.utc_now(), -3600))
    })

    queued = queued(root, "land/a")

    Store.log(dir, %{
      "branch" => "land/a",
      "outcome" => "failed",
      "step" => "proof",
      "finding" => "2 tests failed in proof",
      "time" => later(queued, 1)
    })

    :ok = Queue.dequeue(root, "land/a")
    report(root)

    repo = Gatehouse.Events.context(root)["repo"]
    assert [queued_row, closed] = rows(root, "land.entry/#{repo}/land/a")
    assert queued_row["status"] == "queued"

    assert %{"status" => "failed", "step" => "proof", "finding" => "2_tests_failed_in_proof"} =
             closed
  end

  test "an entry gone with no outcome closes as closed with no step", %{dir: dir} do
    root = repo!(dir, %{})
    queued(root, "land/b")
    :ok = Queue.dequeue(root, "land/b")
    report(root)

    repo = Gatehouse.Events.context(root)["repo"]
    assert [_queued, %{"status" => "closed"} = closed] = rows(root, "land.entry/#{repo}/land/b")
    refute Map.has_key?(closed, "step")
  end
end
