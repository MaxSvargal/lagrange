defmodule Lagrange.Loop.GateTimeMetricsTest do
  # protects: coding-loop/FR-1925 metrics --gate-time reports gate hours per
  # day, class and cause, the repeat hours, and classes a test failing in
  # several changes as flaky, read only.
  use Lagrange.Loop.Case,
    async: false,
    reason: "the command runs mix lagrange.loop in the repository, which changes the process cwd"

  import ExUnit.CaptureIO

  alias Lagrange.Loop.Repo
  alias Lagrange.Loop.Store.Event

  defp gate_run!(root, change, at, data) do
    e =
      Ash.create!(
        Event,
        %{
          repo_root: root,
          change: change,
          kind: "gate_run",
          data: Map.merge(%{"gate" => "precommit", "outcome" => "red_agent"}, data)
        },
        action: :record
      )

    Repo.query!("update events set inserted_at = $1 where seq = $2", [at, e.seq])
    e
  end

  defp failed_log!(dir, name, test) do
    path = Path.join(dir, name)

    File.write!(path, """
    {"name":"tests","status":"failed","findings":[{"file":"test/#{test}","line":1,"message":"1 test failed"}]}

      1) test reads the rows (SomeTest)
         test/#{test}
         Assertion with == failed

    Finished in 30.0 seconds
    5 tests, 1 failure
    """)

    path
  end

  defp red(log, seconds, tree),
    do: %{
      "exit" => 1,
      "failing" => ["tests"],
      "log" => log,
      "duration_ms" => seconds * 1000,
      "tree" => tree,
      "base" => "b1"
    }

  defp gate_time(root, days) do
    out =
      File.cd!(root, fn ->
        capture_io(fn ->
          Mix.Tasks.Lagrange.Loop.command(
            ["metrics", "--gate-time", "--days", "#{days}", "--json"],
            []
          )
        end)
      end)

    JSON.decode!(out)
  end

  defp ago(days),
    do: DateTime.utc_now() |> DateTime.add(-days * 86_400) |> DateTime.truncate(:second)

  @tag scenario: "coding-loop/FR-1925/S3"
  test "a test failing in three changes is flaky, one failing in one change is a defect", %{
    dir: dir
  } do
    root = repo!(dir, %{})

    for change <- ~w(a b c) do
      log = failed_log!(dir, "#{change}.log", "t_test.exs:7")
      gate_run!(root, change, ago(1), red(log, 60, "tree-" <> change))
    end

    for n <- 1..2 do
      log = failed_log!(dir, "d#{n}.log", "u_test.exs:9")
      gate_run!(root, "d", ago(1), red(log, 60, "tree-d#{n}"))
    end

    report = gate_time(root, 3)
    by_change = Enum.group_by(report["runs"], & &1["change"])

    for change <- ~w(a b c) do
      assert [%{"class" => "flaky", "cause" => "t_test.exs:7"}] = by_change[change]
    end

    assert [%{"class" => "defect"}, %{"class" => "defect"}] = by_change["d"]

    assert %{"test" => "t_test.exs:7", "changes" => 3, "runs" => 3, "timed_out" => 0} =
             hd(report["tests"])
  end

  @tag scenario: "coding-loop/FR-1925/S4"
  test "the report sums hours per day, class and repeat", %{dir: dir} do
    root = repo!(dir, %{})
    lint = %{"exit" => 1, "failing" => ["format"], "tree" => "t2", "base" => "b1"}

    gate_run!(root, "g", ago(2), %{
      "exit" => 0,
      "outcome" => "green",
      "duration_ms" => 600_000,
      "tree" => "t1",
      "base" => "b1"
    })

    gate_run!(root, "l", ago(2), Map.put(lint, "duration_ms", 300_000))
    gate_run!(root, "l", ago(1), Map.put(lint, "duration_ms", 900_000))
    gate_run!(root, "l", ago(1), Map.merge(lint, %{"duration_ms" => 400_000, "base" => "b2"}))

    before = Event |> Ash.read!() |> length()
    report = gate_time(root, 3)

    assert [first, second] = report["days"]
    assert first["hours"] == %{"green" => 0.17, "lint" => 0.08}
    assert first["repeat_hours"] == 0.0
    assert second["hours"] == %{"lint" => 0.36}
    assert second["causes"] == %{"lint:format" => 0.36}
    assert second["repeat_hours"] == 0.25
    assert report["repeat_hours"] == 0.25
    assert Event |> Ash.read!() |> length() == before
  end
end
