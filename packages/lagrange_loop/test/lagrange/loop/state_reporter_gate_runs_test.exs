# protects: observability/FR-039 a loop host reports each running gate as state
defmodule Lagrange.Loop.StateReporterGateRunsTest do
  use Lagrange.Loop.Case, async: true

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

  defp put_run(root, id, since) do
    runs = Gatehouse.GateRuns.dir(root)
    File.mkdir_p!(runs)
    file = Path.join(runs, id <> ".json")

    File.write!(
      file,
      JSON.encode!(%{
        "id" => id,
        "gate" => "precommit",
        "repo" => "r",
        "change" => "c1",
        "lane" => "lane/x",
        "since" => since |> DateTime.truncate(:second) |> DateTime.to_iso8601()
      })
    )

    file
  end

  test "a running gate is a running subject {#observability/FR-039/S1}", %{dir: dir} do
    root = repo!(dir, %{})
    started = DateTime.add(DateTime.utc_now(), -120, :second)
    file = put_run(root, "g1", started)

    report(root)
    File.rm!(file)
    report(root)

    assert [running, closed] = rows(root, "gate.run/g1")

    assert %{"status" => "running", "gate" => "precommit", "change" => "c1", "lane" => "lane/x"} =
             running

    assert running["since"] == started |> DateTime.truncate(:second) |> DateTime.to_iso8601()
    assert closed == %{"status" => "closed"}
  end

  test "a stale gate run is not reported", %{dir: dir} do
    root = repo!(dir, %{})
    put_run(root, "old", DateTime.add(DateTime.utc_now(), -2, :day))

    report(root)

    assert rows(root, "gate.run/old") == []
  end
end
