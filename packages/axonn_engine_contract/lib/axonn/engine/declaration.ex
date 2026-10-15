defmodule Axonn.Engine.Declaration do
  @moduledoc """
  The gates the engine itself opens and the artifact types it records,
  declared in the pipeline DSL beside every product's (`agents/FR-392`,
  `agents/FR-439`). It declares no stage.
  """
  use Axonn.Engine.Pipeline.Dsl

  artifacts do
    artifact :stage_output do
      label("Stage output")
      stored(:inline)
      durable(true)
      extract({Axonn.Engine.Artifacts.StageFields, :output})
    end

    artifact :stage_plan do
      label("Stage plan")
      stored(:inline)
      durable(true)
      extract({Axonn.Engine.Artifacts.StageFields, :plan})
    end

    artifact :self_check_detail do
      label("Self-check detail")
      stored(:inline)
      durable(true)
      extract({Axonn.Engine.Artifacts.StageFields, :self_check_detail})
    end

    artifact :executor_recording do
      label("Executor recording")
      stored(:inline)
      durable(true)
      extract({Axonn.Engine.Artifacts.StageFields, :none})
    end
  end

  gates do
    gate(:plan_approval,
      label: "Waiting for you to approve the plan",
      description: """
      The run has said what it intends to do and will not start until the
      person agrees. The plan itself is on the pin above the transcript,
      which is what makes this answerable without
      scrolling.
      """
    )

    gate(:verification_override,
      label: "Waiting for you to decide whether to go ahead anyway",
      description: """
      Verification said no and the person may overrule it. The
      wording avoids "override" because the decision is whether to proceed,
      and the person making it is not administering a system.
      """
    )

    gate(:paused,
      label: "You stopped the run — waiting for what you want next",
      description: """
      The odd one out, and deliberately so: every other
      kind names a decision the pipeline asked for, and this one names nobody
      asking. A person pressed stop, so the run waits for whatever they say
      next -- which may be a sentence, and may be nothing at all.

      ⚠️ Said in the past tense and about the person, not the system. "The
      run is paused" is the state; "you stopped the run" is the reason, and
      the reason is what tells a person the next move is theirs.
      """
    )

    gate(:budget_reached,
      label: "You reached this run's spending limit — waiting for you to continue",
      description: """
      The run's next call did not fit what it had left to spend, or the
      harness stopped a call at its ceiling (`agents/FR-425`). Nothing failed:
      the stage keeps its session, and a lift raises the budget and resumes
      it. At an unpaid plan's hard limit only an upgrade or the renewal lifts
      it, and the card names both.
      """
    )
  end
end
