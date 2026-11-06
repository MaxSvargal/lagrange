defmodule Lagrange.Promoted.LetFlowsAskRerunAndChoose.FlowAsksTest do
  @moduledoc """
  Promoted out of the archived change let-flows-ask-rerun-and-choose.

  `agents/FR-476` S1 to S2, `agents/FR-477` S1 to S2 and `engine/FR-481/S1`:
  a flow step and each map item ask, an answer reruns or replaces the step,
  and the step's state and answers read from `Lagrange.Engine.Steps`.
  """
  use Lagrange.Engine.Test.DataCase, async: true

  alias Lagrange.Engine.Test
  alias Lagrange.Engine.Test.AskFlows

  @moduletag given: [:tenant, scope: :platform_admin]

  setup do
    test = self()
    id = {__MODULE__, make_ref()}

    :telemetry.attach(
      id,
      [:lagrange, :test, :flow_body],
      # Only this test's own bodies: another async test may run the same flow.
      fn _event, _measure, meta, _ ->
        if self() == test or test in (Process.get(:"$callers") || []),
          do: send(test, {:hit, meta.step, meta.data})
      end,
      nil
    )

    on_exit(fn -> :telemetry.detach(id) end)
    :ok
  end

  defp hits(step) do
    receive do
      {:hit, ^step, data} -> [data | hits(step)]
    after
      0 -> []
    end
  end

  defp asked(report), do: Enum.find(report.stages, &(&1.id == report.gate.stage_id))
  defp recorded(report, role), do: Enum.filter(report.stages, &(&1.role == role))
  defp step(report, name), do: Enum.find(report.steps, &(&1.step == name and is_nil(&1.item)))

  @tag subject: "Lagrange.Engine.Flow.Asks/map-items-asked-one-by-one"
  test "map items are asked one by one and a skipped item leaves the join", %{scope: scope} do
    report = Test.run(AskFlows.Scripts, %{"ideas" => ["x", "y", "z"]}, scope: scope)

    assert {asked(report).role, asked(report).item} == {:script, 0}
    report = Test.answer(report, :approve, %{})
    assert asked(report).item == 1
    report = Test.answer(report, :skip, %{})

    assert asked(report).item == 2
    assert recorded(report, :collect) == []
    assert hits(:collect) == []

    assert Enum.map(Enum.filter(report.steps, &(&1.step == :script)), & &1.state) ==
             [:approved, :skipped, :asking]

    report = Test.answer(report, :approve, %{})

    assert report.run.state == :completed
    assert hits(:collect) == [["script of x", "script of z"]]
  end

  @tag subject: "Lagrange.Engine.Flow.Asks/step-without-ask-approved"
  test "a step without an ask is approved and the next step starts without parking",
       %{scope: scope} do
    report = Test.run(Lagrange.Engine.Test.Flows.Fanout, %{"items" => [1, 2]}, scope: scope)

    assert report.run.state == :completed
    assert report.gates == []
    assert report.steps != []
    assert Enum.all?(report.steps, &(&1.state == :approved))
  end

  @tag subject: "Lagrange.Engine.Flow.Asks/regenerate-new-seed-parks-again"
  test "regenerate with a new seed runs a second attempt and parks on the ask again",
       %{scope: scope} do
    report = Test.run(AskFlows.Write, %{"topic" => "cats", "seed" => 1}, scope: scope)
    first = asked(report)

    report = Test.answer(report, :regenerate, %{"seed" => 7})

    assert hits(:write) == [%{"topic" => "cats", "seed" => 1}, %{"topic" => "cats", "seed" => 7}]
    second = asked(report)
    assert {first.attempt, second.attempt} == {1, 2}
    assert second.output == %{"text" => "write of cats", "topic" => "cats", "seed" => 7}
    assert report.run.state != :completed
  end

  @tag subject: "Lagrange.Engine.Flow.Asks/edited-text-replaces-result"
  test "an edited text replaces the result, with its author, without running the step",
       %{scope: scope} do
    report = Test.run(AskFlows.Write, %{"topic" => "cats"}, scope: scope)
    report = Test.answer(report, :edit, %{"text" => "my own words"})

    assert report.run.state == :completed
    assert [_written] = hits(:write)

    replaced = report |> recorded(:write) |> Enum.max_by(& &1.attempt)
    assert replaced.output == %{"text" => "my own words"}
    assert replaced.input["actor"] == scope.actor.id
    assert [_posted] = recorded(report, :post)
  end

  @tag scenario: "engine/FR-481/S1"
  test "a step regenerated twice and approved lists its answers in order", %{scope: scope} do
    report = Test.run(AskFlows.Write, %{"topic" => "cats"}, scope: scope)
    report = Test.answer(report, :regenerate, %{"seed" => 2})
    report = Test.answer(report, :regenerate, %{"seed" => 3})
    report = Test.answer(report, :approve, %{})

    write = step(report, :write)

    assert write.state == :approved
    assert Enum.map(write.history, & &1.action) == ["regenerate", "regenerate", "approve"]
    assert Enum.map(write.history, & &1.inputs) == [%{"seed" => 2}, %{"seed" => 3}, %{}]
    assert Enum.all?(write.history, &(&1.actor == scope.actor.id))
    times = Enum.map(write.history, & &1.at)
    assert times == Enum.sort(times, DateTime)
  end
end

defmodule Lagrange.Promoted.LetFlowsAskRerunAndChoose.FlowJobsTest do
  @moduledoc """
  Promoted out of the archived change let-flows-ask-rerun-and-choose.

  `agents/FR-480` S1 to S2: a provider job is a step that waits for its
  signal, or its poll, and a deadline releases its reservation.
  """
  use Lagrange.Engine.Test.DataCase, async: true

  alias Lagrange.Engine.Test
  alias Lagrange.Engine.Test.AskFlows

  @moduletag given: [:tenant, scope: :platform_admin]
  @job {AskFlows.Bodies.Job, "j1"}

  setup do
    test = self()
    id = {__MODULE__, make_ref()}
    :persistent_term.erase(@job)

    :telemetry.attach(
      id,
      [:lagrange, :test, :flow_body],
      # Only this test's own bodies: another async test may run the same flow.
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

  defp render(report), do: Enum.find(report.stages, &(&1.role == :render_job))

  @tag subject: "Lagrange.Engine.Flow/job-webhook-completes-step"
  test "a webhook completes the step, its cost settles once, and the next step runs",
       %{scope: scope} do
    report = Test.run(AskFlows.Jobs, %{"topic" => "film"}, scope: scope)

    assert report.run.state == :waiting
    assert render(report).job_ref == "j1"
    assert Decimal.equal?(report.run.reserved_usd, Decimal.new("0.50"))

    report =
      Test.signal(report, :job, %{
        "job_ref" => "j1",
        "result" => %{"url" => "https://cdn.test/j1.mp4"},
        "cost_usd" => "0.30"
      })

    assert report.run.state == :completed
    assert render(report).output == %{"url" => "https://cdn.test/j1.mp4"}
    assert Decimal.equal?(report.run.spent_usd, Decimal.new("0.30"))
    assert Decimal.equal?(report.run.reserved_usd, 0)
    assert [_after] = Enum.filter(report.stages, &(&1.role == :after_job))

    again = Test.signal(report, :job, %{"job_ref" => "j1", "cost_usd" => "0.30"})
    assert Decimal.equal?(again.run.spent_usd, Decimal.new("0.30"))
  end

  @tag subject: "Lagrange.Engine.Flow/job-lost-webhook-recovered-by-poll"
  test "a lost webhook is recovered by the next poll", %{scope: scope} do
    report = Test.run(AskFlows.Jobs, %{"topic" => "film"}, scope: scope)
    assert report.run.state == :waiting

    :persistent_term.put(@job, {:done, %{"url" => "https://cdn.test/polled.mp4"}, "0.20"})
    report = Test.tick(report, 1_000)

    assert report.run.state == :completed
    assert render(report).output == %{"url" => "https://cdn.test/polled.mp4"}
    assert {:status, "j1"} in hits(:render_job)
    assert Decimal.equal?(report.run.spent_usd, Decimal.new("0.20"))
  end

  @tag subject: "Lagrange.Engine.Flow/job-deadline-fails-step-releases"
  test "a deadline fails the step with :job_timeout, releases its reservation and cancels",
       %{scope: scope} do
    report = Test.run(AskFlows.Jobs, %{"topic" => "film"}, scope: scope)
    report = Test.tick(report, 11_000)

    assert report.run.state == :failed
    assert report.run.failed_stage == :render_job
    assert Enum.any?(report.events, &(inspect(&1.payload) =~ "job_timeout"))
    assert {:cancel, "j1"} in hits(:render_job)
    assert Decimal.equal?(report.run.reserved_usd, 0)
    assert Decimal.equal?(report.run.spent_usd, 0)
  end
end

defmodule Lagrange.Promoted.LetFlowsAskRerunAndChoose.FlowRollbackTest do
  @moduledoc """
  Promoted out of the archived change let-flows-ask-rerun-and-choose.

  `agents/FR-478` S1 to S2: a rollback marks the target's dependants stale,
  an unchanged one takes its stored result at no cost, and a changed one
  reruns its dependants in order.
  """
  use Lagrange.Engine.Test.DataCase, async: true

  alias Lagrange.Engine.Test
  alias Lagrange.Engine.Test.AskFlows

  @moduletag given: [:tenant, scope: :platform_admin]

  setup do
    test = self()
    id = {__MODULE__, make_ref()}

    :telemetry.attach(
      id,
      [:lagrange, :test, :flow_body],
      # Only this test's own bodies: another async test may run the same flow.
      fn _event, _measure, meta, _ ->
        if self() == test or test in (Process.get(:"$callers") || []),
          do: send(test, {:hit, meta.step, meta.data})
      end,
      nil
    )

    on_exit(fn -> :telemetry.detach(id) end)
    :ok
  end

  defp hits(step) do
    receive do
      {:hit, ^step, data} -> [data | hits(step)]
    after
      0 -> []
    end
  end

  defp asked(report), do: Enum.find(report.stages, &(&1.id == report.gate.stage_id)).role
  defp state(report, name), do: Enum.find(report.steps, &(&1.step == name)).state
  defp rows(report, role), do: Enum.filter(report.stages, &(&1.role == role))

  defp at_c(scope) do
    report = Test.run(AskFlows.Chain, %{"topic" => "t"}, scope: scope)
    assert asked(report) == :chain_a
    report = Test.answer(report, :approve, %{})
    assert asked(report) == :chain_b
    report = Test.answer(report, :approve, %{})
    assert asked(report) == :chain_c
    report
  end

  @tag subject: "Lagrange.Engine.Flow.Asks/rollback-reuses-unchanged-step"
  test "an unchanged step is reused after a rollback and a step off the path is never stale",
       %{scope: scope} do
    report = at_c(scope)
    spent = report.run.spent_usd

    report = Test.answer(report, :back, %{"rollback_to" => "chain_b"})

    assert asked(report) == :chain_b
    assert state(report, :chain_c) == :stale
    assert state(report, :chain_d) == :pending

    report = Test.answer(report, :approve, %{})

    assert asked(report) == :chain_c
    assert length(hits(:chain_c)) == 1
    [first, reused] = Enum.sort_by(rows(report, :chain_c), & &1.attempt)
    assert reused.reused_from_stage_id == first.id
    assert reused.output == first.output
    assert Decimal.equal?(reused.reserved_usd, 0)
    assert Decimal.equal?(report.run.spent_usd, spent)
    assert Decimal.equal?(report.run.reserved_usd, 0)

    report = Test.answer(report, :approve, %{})

    assert report.run.state == :completed
    assert Enum.all?(rows(report, :chain_d), &is_nil(&1.stale_at))
  end

  @tag subject: "Lagrange.Engine.Flow.Asks/rollback-reruns-changed-dependants"
  test "a changed step reruns its dependants in order, each reserving first", %{scope: scope} do
    report = at_c(scope)
    report = Test.answer(report, :back, %{"rollback_to" => "chain_a"})

    assert asked(report) == :chain_a
    assert {state(report, :chain_b), state(report, :chain_c)} == {:stale, :stale}

    report = Test.answer(report, :retopic, %{"topic" => "u"})
    assert asked(report) == :chain_a
    report = Test.answer(report, :approve, %{})
    assert asked(report) == :chain_b
    report = Test.answer(report, :approve, %{})
    assert asked(report) == :chain_c
    report = Test.answer(report, :approve, %{})

    assert report.run.state == :completed
    assert [_, %{"text" => "chain_a of u"}] = hits(:chain_b)
    assert [_, %{"text" => "chain_b of chain_a of u"}] = hits(:chain_c)

    [b2, c2] =
      for role <- [:chain_b, :chain_c], do: report |> rows(role) |> Enum.max_by(& &1.attempt)

    assert DateTime.compare(b2.finished_at, c2.started_at) != :gt
    assert Decimal.equal?(report.run.spent_usd, Decimal.new("0.50"))
    assert Decimal.equal?(report.run.reserved_usd, 0)
  end
end

defmodule Lagrange.Promoted.LetFlowsAskRerunAndChoose.FlowVariantsTest do
  @moduledoc """
  Promoted out of the archived change let-flows-ask-rerun-and-choose.

  `agents/FR-479/S1`: a step offers three variants and only the chosen one flows on.
  """
  use Lagrange.Engine.Test.DataCase, async: true

  alias Lagrange.Engine
  alias Lagrange.Engine.Test
  alias Lagrange.Engine.Test.AskFlows

  @moduletag given: [:tenant, scope: :platform_admin]

  setup do
    test = self()
    id = {__MODULE__, make_ref()}

    :telemetry.attach(
      id,
      [:lagrange, :test, :flow_body],
      # Only this test's own bodies: another async test may run the same flow.
      fn _event, _measure, meta, _ ->
        if self() == test or test in (Process.get(:"$callers") || []),
          do: send(test, {:hit, meta.step, meta.data})
      end,
      nil
    )

    on_exit(fn -> :telemetry.detach(id) end)
    :ok
  end

  defp hits(step) do
    receive do
      {:hit, ^step, data} -> [data | hits(step)]
    after
      0 -> []
    end
  end

  @tag subject: "Lagrange.Engine.Flow.Asks/chosen-variant-flows-on"
  test "only the chosen variant flows on, and all three stay in the run", %{scope: scope} do
    report = Test.run(AskFlows.Variants, %{"topic" => "sea"}, scope: scope)

    variants = Enum.filter(report.stages, &(&1.role == :cover and is_integer(&1.variant)))
    assert Enum.sort(Enum.map(variants, & &1.variant)) == [0, 1, 2]
    assert Enum.sort(Enum.map(variants, & &1.output["seed"])) == [1, 2, 3]
    assert report.gate.kind == :step_pick
    assert hits(:use_cover) == []

    report = Test.answer(report, :approve, %{"variant" => "1"})

    assert report.run.state == :completed
    assert [%{"seed" => 2, "text" => "cover of sea"}] = hits(:use_cover)

    ids = MapSet.new(variants, & &1.id)
    listed = Engine.list_run_artifacts!(report.run.id, scope: scope)

    listed_from =
      for artifact <- listed,
          MapSet.member?(ids, artifact.stage_id),
          uniq: true,
          do: artifact.stage_id

    assert length(listed_from) == 3
  end
end
