defmodule Lagrange.Engine.Declaration do
  @moduledoc """
  The gates the engine itself opens, the causes it ends a run with and the
  artifact types it records, declared in the pipeline DSL beside every
  product's (`agents/FR-392`, `agents/FR-439`). It declares no stage.
  """
  @moduledoc tier: :extension
  use Lagrange.Engine.Flow

  artifacts do
    artifact :stage_output do
      label("Stage output")
      stored(:inline)
      durable(true)
      extract({Lagrange.Engine.Artifacts.StageFields, :output})
    end

    artifact :stage_plan do
      label("Stage plan")
      stored(:inline)
      durable(true)
      extract({Lagrange.Engine.Artifacts.StageFields, :plan})
    end

    artifact :self_check_detail do
      label("Self-check detail")
      stored(:inline)
      durable(true)
      extract({Lagrange.Engine.Artifacts.StageFields, :self_check_detail})
    end

    artifact :size do
      label("Stage size")
      stored(:inline)
      durable(true)
      extract({Lagrange.Engine.Artifacts.StageFields, :size})
    end

    artifact :executor_recording do
      label("Executor recording")
      stored(:inline)
      durable(true)
      extract({Lagrange.Engine.Artifacts.StageFields, :none})
    end
  end

  causes do
    cause(:ok,
      label: "Finished",
      description: """
      The successful end. Written by `:complete` on a run, and by
      a stage that did what it was asked -- including a Verifier that
      returned a negative verdict, which is that stage succeeding at its job.
      """
    )

    cause(:self_check_failed,
      label: "The agent's own check did not pass",
      description: """
      The role checked its own work and said no, and a failed
      self-check may not proceed. Distinct from the driver being bypassed --
      a stage reaching execution with no plan or no self-check is
      `:unexpected_fault`, because that is a defect in the platform rather
      than a judgment by a role.
      """
    )

    cause(:escalated,
      label: "Planned first: the change was bigger than it looked",
      description: """
      A coder stage's outcome, never a run's: its plan went over the
      route's escalation bounds (`agents/FR-289`), so it settled without
      writing and the planner runs before a new coder stage.
      """
    )

    cause(:execution_failed,
      label: "The agent could not finish the step",
      description: """
      The role was asked to do its work and could not. Kept apart from
      `:verification_exhausted`, where the roles each did what they were
      asked and the answer simply did not converge.
      """
    )

    cause(:recording_missing,
      label: "A replay asked for a call that was never recorded",
      description: """
      A replayed run (`agents/FR-421/S2`) reached an executor call its
      recordings do not hold. The run never calls the executor live in its
      place, which would spend money on a run that serves no person. The
      detail names the missing key, the nearest recorded key and the
      components they differ in, so the operator knows what to record again.
      """
    )

    cause(:product_missing,
      label: "A step did not produce what it promised",
      description: """
      A tool stage finished without one of the artifact types its stage
      declares it produces (`agents/FR-415/S3`). The detail names the
      missing types.
      """
    )

    cause(:tool_failed,
      label: "A step's tool failed",
      description: """
      A tool stage's tool raised or answered a failure (`agents/FR-415/S4`).
      The detail carries the tool's own reason.
      """
    )

    cause(:verification_exhausted,
      label: "Ran out of attempts to get it right",
      description: """
      `008-FR-030`'s bound on the Coder<->Verifier loop was reached.
      The roles did what they were asked; the result did not
      converge within the configured number of round trips.
      """
    )

    cause(:sandbox_lost,
      label: "The environment went away mid-run",
      description: """
      `007-FR-043`, and no producer today -- kept rather than dropped (D90,
      D91). The requirement was implemented entirely inside the sandbox step
      D89 removed from the stage worker, so no run reaches this
      cause: the hazard it names -- a run carrying a `sandbox_ref` into a
      stage after that sandbox was destroyed -- cannot occur while nothing
      writes `sandbox_ref`. The requirement is dormant, not withdrawn, and
      revives when `012`'s `execute/3` seam gives a role something to hold a
      sandbox *for*. Removing the value would make that a schema migration
      rather than a restore, and would erase the cause from runs that already
      ended this way.
      """
    )

    cause(:environment_conflict,
      label: "Another run held the environment",
      description: """
      `FR-042`. The conflict is decided at the moment a run tries to start,
      so a run that loses it has never been `:running` -- which is why
      `:fail` reaches this cause from `:admitted` as well. A closed set with
      a member no transition can write is worse than an open one, because it
      reads as covered.
      """
    )

    cause(:gate_expired,
      label: "Nobody answered in time",
      description: """
      A parked run's gate deadline passed. Only a parked run expires; a
      running run that overruns is `:timeout` instead, and the two are
      separate because one is waiting on a person and the other is not.
      """
    )

    cause(:rejected_at_gate,
      label: "Sent back and stopped",
      description: """
      Added by Phase 5, and its absence was `FR-081`'s own failure mode
      caught in the act. A person rejecting a role's output at a gate and
      choosing to stop is not a timeout, not the agent breaking, and not a
      cancellation -- the three it would otherwise have collapsed into.
      `FR-054` requires the platform record which of two things a rejection
      did.
      """
    )

    cause(:cancelled_by_user,
      label: "Stopped by a person",
      description: """
      One of the three cancellations, and the only one somebody
      chose. Cancellable before the run has ever executed, which is why
      `:cancel` reaches it from `:admitted`.
      """
    )

    cause(:cancelled_tenant_inactive,
      label: "Stopped because the account went inactive",
      description: """
      The tenant stopped being entitled to run work while this run was in
      flight. A cancellation rather than a failure: nothing about the work
      went wrong.
      """
    )

    cause(:cancelled_thread_deleted,
      label: "Stopped because the conversation was deleted",
      description: """
      The thread the run belonged to was deleted underneath it. The run stays
      readable afterwards -- `FR-016` requires every executed role's record
      survive the run's end.
      """
    )

    cause(:cancelled_with_parent,
      label: "Stopped with the run that started it",
      description: """
      A child flow run whose parent was cancelled, failed or stranded
      (`agents/FR-468`). Only a child started with `parent: :cancel` is
      stopped this way; a detached child runs on.
      """
    )

    cause(:rerouted,
      label: "Moved to a fully planned run",
      description: """
      A quick change the person asked to plan fully before it wrote
      anything: `Run`'s `:reroute` ends it, and a
      run for the same sentence starts on `app_feature`. A handover the
      person chose, not a failure, and not a wall.
      """
    )

    cause(:stranded,
      label: "Nothing was left to advance it",
      description: """
      The platform ended the run because nothing remained that could move it
      on: no open gate, no live stage, no live sandbox, and no terminal state
      of its own. A run whose gate is cancelled ends here; otherwise it sits
      in `:awaiting_input` across reloads, with the studio reporting the
      agents as working.

      Deliberately **not** `:timeout`, which is a running run overrunning a
      bound -- a stranded run is not running, and telling a person it took too
      long sends them to wait for work nobody is doing. Deliberately not
      `:unexpected_fault` either: the platform's defect channel would say
      something broke, when what happened is that the thing holding the run
      open went away and left it whole.
      """
    )

    cause(:timeout,
      label: "Stopped answering",
      description: """
      A running run went **silent** for longer than
      the harness's `no_output_deadline_ms`: nothing was
      produced for it, and what is wrong is the invocation rather than the
      allowance. Deliberately not `:gate_expired`, which is a deadline on a
      person answering rather than on the platform working.

      ⚠️ Silence only. A stage that was busy the whole time
      and simply ran out of allowance is `:stage_ceiling`, and the two must
      not be collapsed: a coder stage that streams for eleven minutes and
      ends here sends its operator looking for a model that stopped
      answering. One is fixed by looking at the invocation, the other by
      raising a number.
      """
    )

    cause(:stage_ceiling,
      label: "Ran longer than the stage is allowed",
      description: """
      A running run was **working** and reached
      its role's `stage_ceiling_ms`, the wall clock its role
      is allowed. Nothing is wrong with the invocation: it
      was producing when it was stopped, and the thing a person does next is
      raise the ceiling for that role or make the stage smaller.

      The detail carries both the ceiling and the role, because a ceiling
      that is not stated is not actionable -- the reader cannot tell an
      oversized build from a mis-set number -- and because the ceilings are
      per role, so knowing which one expired is knowing which key to set.
      """
    )

    cause(:continuations_exhausted,
      label: "Continued as far as it is allowed",
      description: """
      A stage kept running out of harness room and was continued
      as many times as the continuation bound allows without ever
      satisfying its contract. Each continuation was the
      same attempt against the same session -- nothing was retried and no
      judgment was made -- so this is neither `:attempts_exhausted` (the
      platform failing at something it kept trying) nor
      `:verification_exhausted` (two roles that did not converge).

      What a person does next is read the last transcript: a build that is
      genuinely bigger than ten continuations wants a bigger bound or a
      smaller stage, while a role looping on nothing wants its prompt looked
      at. Distinct from `:stage_ceiling` and `:timeout` because nothing
      expired -- the stage was stopped by a count, not by a clock.
      """
    )

    cause(:pauses_exhausted,
      label: "Paused and continued as often as it is allowed",
      description: """
      A person paused the stage and spoke to it again until
      the continuation bound was spent, and then asked
      for one more. The allowance is the SAME one
      `:continuations_exhausted` names and is spent from the same counter --
      a resume relaunches the parked stage against its own session, which is
      a continuation by any other name -- so what separates the two causes is
      not how much was left but **who spent it**.

      That distinction is the whole reason this value exists. A run ended
      here was going exactly as asked; it stopped because the person driving
      it kept pausing and steering, and the thing they do next is start a new
      run or raise the bound. Reading `:continuations_exhausted` there would
      send them to a transcript looking for a role that had looped on
      nothing, and there is no such role.
      """
    )

    cause(:unexpected_fault,
      label: "Something broke that should not have",
      description: """
      The platform's own defect channel. A stage that reached execution with
      no plan or no self-check, a design attempted on a run whose briefing
      has not settled, and a crash in the driver all land here -- each with
      its refusal named in the payload, so the cause staying general does not
      make the reason general.
      """
    )

    cause(:flow_changed,
      label: "The process changed in an update, so this run could not go on; start it again",
      description: """
      A deploy removed or renamed the step or flow a run was at, and no
      `was:` or `retire` declared where it continues (`agents/FR-543`). The
      ending names the flow and the step. Nothing faulted: the flow-steps
      gate refuses such a change before it ships.
      """
    )

    cause(:attempts_exhausted,
      label: "The platform ran out of attempts",
      description: """
      A background worker gave up after the last of its job's attempts rather
      than on a refusal, and `agents` requires a person reading the run
      afterwards be able to tell those apart. Deliberately not
      `:verification_exhausted`, which is the Coder<->Verifier loop not
      converging -- the roles there each did what they were asked, whereas
      this is the platform failing to complete a step it kept retrying.
      Deliberately not `:unexpected_fault` either: that is the refusal
      channel, and the whole distinction is that this run was retried and
      that one was not.
      """
    )

    cause(:not_implemented,
      label: "This part is not built yet",
      description: """
      In the set on purpose: a role stub blocked on another spec must
      terminate distinguishably rather than reporting success. A stub
      returning `:ok` is the vertical slice's first recorded lesson wearing
      new clothes.

      ⚠️ Nothing writes it today, and that is new. Every declared
      role has had a module since
      `let-the-build-stage-actually-build` built the Verifier, so
      the stage worker's `implemented_role/3` has no role left
      to refuse. It stays for `:sandbox_lost`'s reason -- removing it is a
      schema migration and it would erase the cause from the runs that
      already ended this way, including the Studio run that ended "Run
      stopped during review (this part is not built yet)" -- and it is
      written again by the first role added to the enum without one.
      """
    )
  end

  gates do
    gate :plan_approval do
      label("Waiting for you to approve the plan")

      description("""
      The run has said what it intends to do and will not start until the
      person agrees. The plan itself is on the pin above the transcript,
      which is what makes this answerable without
      scrolling.
      """)

      as(:buttons)
      action(:approve, label: "Approve the plan", style: :primary)
      action(:revise, label: "Plan again", inputs: [], effect: {:reruns, :origin})
      action(:stop, label: "Stop", style: :danger, inputs: [], effect: :cancel)
    end

    gate :verification_override do
      label("Waiting for you to decide whether to go ahead anyway")

      description("""
      Verification said no and the person may overrule it. The
      wording avoids "override" because the decision is whether to proceed,
      and the person making it is not administering a system.
      """)

      as(:buttons)
      action(:override, label: "Go ahead anyway", style: :primary)
      action(:revise, label: "Try again", inputs: [], effect: {:reruns, :origin})
      action(:stop, label: "Stop", style: :danger, inputs: [], effect: :cancel)
    end

    gate :paused do
      label("You stopped the run — waiting for what you want next")

      description("""
      The odd one out, and deliberately so: every other
      kind names a decision the pipeline asked for, and this one names nobody
      asking. A person pressed stop, so the run waits for whatever they say
      next -- which may be a sentence, and may be nothing at all.

      ⚠️ Said in the past tense and about the person, not the system. "The
      run is paused" is the state; "you stopped the run" is the reason, and
      the reason is what tells a person the next move is theirs.
      """)

      as(:buttons)
      action(:resume, label: "Resume", style: :primary)
      action(:stop, label: "Stop", style: :danger, inputs: [], effect: :cancel)
    end

    gate :bound_spent do
      label("Ran out of attempts to get it right - waiting for you")

      description("""
      A flow that declares `on_bound: :park` spent its verification bound
      (`engine/FR-561`). Nothing failed: the gate carries the last verdict,
      and trying again resumes the step with a fresh bound. It waits on a
      person and does not expire.
      """)

      as(:buttons)
      expires?(false)

      action(:try_again,
        label: "Try again",
        style: :primary,
        inputs: [],
        effect: {:reruns, :origin}
      )

      action(:stop, label: "Stop", style: :danger, inputs: [], effect: :cancel)
    end

    gate :budget_reached do
      label("This run paused at a credit limit — waiting for you")

      description("""
      The run's next call did not fit what it had left to spend, or the
      harness stopped a call at its ceiling (`agents/FR-425`). Nothing failed:
      the stage keeps its session, and a lift raises the budget and resumes
      it. At an unpaid plan's hard limit only an upgrade or the renewal lifts
      it, and the card names both.
      """)

      as(:buttons)
      action(:continue, label: "Continue", style: :primary)
    end
  end
end
