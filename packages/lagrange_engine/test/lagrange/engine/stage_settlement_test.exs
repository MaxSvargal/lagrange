defmodule Lagrange.Engine.StageSettlementTest do
  @moduledoc """
  `agents/FR-410`, `agents/FR-411`: a finished stage's `after` checks judge
  the artifact it produced, and its gate opens only once their verdicts are
  recorded.
  """
  use Lagrange.Engine.Test.Case, async: true

  alias Lagrange.Engine.Check.Verdict
  alias Lagrange.Engine.Test.EchoPipeline

  setup ctx, do: %{report: run(EchoPipeline, "say it once", scope: ctx.scope)}

  @tag subject: "Lagrange.Engine.Check.Verdict/check-judges-artifact-stage-produced"
  test "a check judges the artifact its stage produced", %{report: report} do
    assert [%{type: :shouted} = shouted] = report.artifacts
    assert [%Verdict{check: :heard, verdict: :passed} = verdict] = report.verdicts
    assert verdict.artifact_id == shouted.id
    assert verdict.report == %{"heard" => shouted.id, "said" => "say it once"}
  end

  @tag subject: "Lagrange.Engine.StageSettlement/gate-opens-only-after-stage"
  test "a gate opens only after its stage's verdicts are recorded", %{report: report} do
    assert report.run.state == :awaiting_input
    assert report.gate.kind == :echo_ack

    [judged] = for event <- report.events, event.kind == :check_judged, do: event.seq
    [opened] = for event <- report.events, event.kind == :gate_opened, do: event.seq

    assert judged < opened
  end
end
