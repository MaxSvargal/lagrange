defmodule Lagrange.Engine.Flow.RunnerBlocksTest do
  @moduledoc """
  Characterization of `Lagrange.Engine.Flow.Runner`'s blocks before they move
  into their own modules: a `map` join, a provider job's poll and a wait's
  deadline.
  """
  # Sync: node_global -- the provider job fixture keeps its status in a shared persistent term
  use Lagrange.Engine.Test.DataCase, async: false

  alias Lagrange.Engine.Clock
  alias Lagrange.Engine.Test
  alias Lagrange.Engine.Test.AskFlows
  alias Lagrange.Engine.Test.DeadlineFlows
  alias Lagrange.Engine.Test.Flows

  @moduletag given: [:tenant, scope: :platform_admin]

  @job {AskFlows.Bodies.Job, "j1"}

  setup do
    test = self()
    id = {__MODULE__, make_ref()}

    :telemetry.attach(
      id,
      [:lagrange, :test, :flow_body],
      fn _event, _measure, meta, _ ->
        if self() == test or test in (Process.get(:"$callers") || []),
          do: send(test, {:hit, meta.step, meta.data})
      end,
      nil
    )

    on_exit(fn ->
      :telemetry.detach(id)
      :persistent_term.erase(@job)
    end)

    :ok
  end

  defp hits(step) do
    receive do
      {:hit, ^step, data} -> [data | hits(step)]
    after
      0 -> []
    end
  end

  defp stages(report, role), do: Enum.filter(report.stages, &(&1.role == role))

  @tag subject: "Lagrange.Engine.Flow.Runner/map-joins-once-in-item-order"
  test "a map over three items joins once with three results in item order", %{scope: scope} do
    report = Test.run(Flows.Fanout, %{"items" => [1, 2, 3]}, scope: scope)

    assert report.run.state == :completed
    assert [map] = Enum.filter(stages(report, :each), &is_nil(&1.item))
    assert map.output == %{"results" => [%{"value" => 2}, %{"value" => 4}, %{"value" => 6}]}
    assert Enum.sort(Enum.map(stages(report, :double), & &1.item)) == [0, 1, 2]
    assert hits(:sum) == [[2, 4, 6]]
  end

  @tag subject: "Lagrange.Engine.Flow.Runner/polled-job-finishes-its-step"
  test "a submitted step parks, and a poll answering done finishes it with the polled output",
       %{scope: scope} do
    report = Test.run(AskFlows.Jobs, %{"topic" => "film"}, scope: scope)

    assert report.run.state == :waiting
    assert [%{finished_at: nil, job_ref: "j1"}] = stages(report, :render_job)

    :persistent_term.put(@job, {:done, %{"url" => "https://cdn.test/char.mp4"}, "0.10"})
    report = Test.tick(report, 1_000)

    assert report.run.state == :completed
    assert [render] = stages(report, :render_job)
    assert render.output == %{"url" => "https://cdn.test/char.mp4"}
    assert {:status, "j1"} in hits(:render_job)
    assert [_after] = stages(report, :after_job)
  end

  @tag subject: "Lagrange.Engine.Flow.Runner/signal-wait-takes-its-deadline-step"
  test "a signal wait past its deadline takes its on_deadline step", %{scope: scope} do
    Clock.Fake.bind(~U[2026-11-20 10:00:00Z])
    report = Test.run(DeadlineFlows.MonthClose, %{}, scope: scope)
    assert report.run.state == :waiting

    report = Test.tick(report, :timer.hours(24 * 6))

    assert report.run.state == :completed
    assert [paid] = stages(report, :paid)
    assert paid.output == %{"deadline_passed" => true}
    assert [_remind] = stages(report, :remind)
    assert stages(report, :close) == []
  end
end
