defmodule Lagrange.Loop.FailedWaitLineTest do
  # protects: coding-loop/FR-571 a failed change's wait line names its class
  # and its next step, and a failure with neither a retry nor an item is an
  # alarm in metrics and status.
  @moduledoc """
  On 2026-11-19 the RESHER watch's wait lines read "the watch does not
  start it again" for loops that had failed days before.
  """
  use Lagrange.Loop.Case, async: false

  alias Lagrange.Loop.Status
  alias Lagrange.Loop.Store.{Event, Loop}

  defp failed!(root, change, events) do
    commit = git!(root, ["rev-parse", "HEAD"])

    loop =
      Ash.create!(
        Loop,
        %{repo_root: root, changes: [change], base: "main", kind: "code", commit: commit},
        action: :start
      )

    for {kind, data} <- events do
      Ash.create!(
        Event,
        %{loop_id: loop.id, repo_root: root, change: change, kind: kind, data: data},
        action: :record
      )
    end

    Ash.update!(loop, %{outcome: :failed}, action: :finish)
  end

  defp approved(id, meta \\ ""),
    do: {id, planned("status: approved\n" <> meta, %{tasks: tasks(["1.1 First"])})}

  defp said do
    receive do
      {:mix_shell, :info, [text]} -> [text | said()]
    after
      0 -> []
    end
  end

  @tag scenario: "coding-loop/FR-571/S1"
  test "the wait line names the pending retry", %{dir: dir} do
    root =
      repo!(dir, Map.new([approved("c"), approved("f", "depends_on: [c]\n")]),
        config: "[health: [failed_retries: 2]]"
      )

    failed!(root, "c", [{"harness_fault", %{"reason" => "turn timed out after 1800 s"}}])
    decision = tick(root, now: DateTime.utc_now())
    waiting = Map.new(decision.waiting)

    assert waiting["c"] =~ ~r/failed \(transient\); retries at \S+ \(retry 1 of 2\)/
    refute waiting["c"] =~ "the watch does not start it again"
    assert waiting["f"] =~ "c"
    assert waiting["f"] =~ ~r/failed \(transient\); retries at \S+ \(retry 1 of 2\)/
  end

  @tag scenario: "coding-loop/FR-571/S2"
  test "an untriaged failure is an alarm", %{dir: dir} do
    root = repo!(dir, Map.new([approved("c")]))
    loop = failed!(root, "c", [])
    LagrangeTestKit.Shell.capture()

    File.cd!(root, fn -> Mix.Tasks.Lagrange.Loop.run(["metrics", "--days", "1", "--json"]) end)
    assert [json] = said()
    assert [%{"untriaged" => 1}, %{"untriaged" => 1}] = JSON.decode!(json)

    assert [warning] =
             root |> Status.report() |> String.split("\n") |> Enum.filter(&(&1 =~ "warning:"))

    assert warning =~ "c: loop #{String.slice(loop.id, 0, 8)} failed"
  end
end
