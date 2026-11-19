defmodule Lagrange.Engine.Run.Lifecycle do
  @moduledoc """
  The run's states, admissions and transitions, the sweeps that end it, their
  effects and the terminal tail (`engine/FR-435`).
  """
  @moduledoc tier: :internal
  use Spark.Dsl.Fragment,
    of: Ash.Resource,
    extensions: [AshStateMachine, AshOban, Lagrange.Resource.Effects]

  alias Lagrange.Engine.Run.Effects

  # ⚠️ Two questions, two lists: the thread slot and the tenant cap count
  # different states.
  #
  # At most one actively executing run **per thread**. A run parked at a
  # gate still owns its thread's slot, so `awaiting_input` is in this list, and this
  # is the list the partial unique index names.
  @thread_slot_states [:running, :awaiting_input]

  # A suspended run "consumes no execution capacity and does not count
  # against its tenant's concurrent-run cap". A parked run holds no Oban job, no
  # stage process and no queue slot, so a tenant with its cap's worth of runs at
  # gates can still start one.
  #
  # ⚠️ Module attributes, not functions: the DSL expands before the module's
  # functions exist, and each must be the list its reader names.
  @executing_states [:running]

  # The five actions that end a run, which share the terminal tail below.
  @terminal_actions [:complete, :fail, :cancel, :reroute, :strand, :expire]

  # Four ends, never collapsed. Named as a list because the reconciler,
  # `:release`'s validation and the port's projection all ask "is this over".
  @terminal_states [:completed, :failed, :cancelled, :expired]

  @doc false
  def thread_slot_states, do: @thread_slot_states

  @doc false
  def executing_states, do: @executing_states

  @doc false
  def terminal_states, do: @terminal_states

  state_machine do
    initial_states([:admitted])
    default_initial_state(:admitted)

    transitions do
      transition(:start, from: :admitted, to: :running)
      transition(:park, from: :running, to: :awaiting_input)
      transition(:resume, from: :awaiting_input, to: :running)
      transition(:complete, from: :running, to: :completed)
      # ⚠️ `:admitted` is a source: `:environment_conflict` is decided as
      # a run tries to start, so the loser was never `:running`. A closed cause set
      # with a member no transition can write would read as covered.
      transition(:fail, from: [:admitted, :running, :awaiting_input, :waiting], to: :failed)
      # Cancellable before it has ever executed.
      transition(:cancel, from: [:admitted, :running, :awaiting_input, :waiting], to: :cancelled)
      transition(:reroute, from: [:admitted, :running, :awaiting_input, :waiting], to: :cancelled)
      # The sweep's ending, from the same sources as `:fail`, but its own
      # transition: the cause is always `:stranded`, and an argument would let a
      # caller strand a run for some other reason.
      transition(:strand, from: [:admitted, :running, :awaiting_input, :waiting], to: :failed)
      # Only a parked run expires -- expiry is a gate's deadline passing
      # (`:gate_expired`), and a running run that overruns is a `:timeout`
      # failure instead.
      transition(:expire, from: :awaiting_input, to: :expired)
      # A flow run at a `wait` step (`agents/FR-464`): it holds no job and no
      # slot until a check finds its condition met.
      transition(:wait, from: :running, to: :waiting)
      transition(:wake, from: :waiting, to: :running)
    end
  end

  # The per-record sweeps over this resource. No trigger sets `where:`: each read
  # action already states its whole filter, and restating it here could drift.
  #
  # ⚠️ Every trigger's queue is `trigger_convergence`, configured in
  # `config/config.exs`: `AshOban.config/2` refuses to boot with a trigger whose
  # queue is unconfigured.
  #
  # ⚠️ Never `state: :paused`: that option is Oban Pro-only and raises at boot on
  # this umbrella's OSS `oban` (see `Lagrange.Engine.Gate`'s `:expire` trigger).
  oban do
    triggers do
      trigger :abandoned do
        action(:cancel)
        read_action(:abandoned)

        list_tenants(
          {Lagrange.Engine.Tenants.WithWork, resource: Lagrange.Engine.Run, read: :abandoned}
        )

        # The run's thread was deleted, so there is no actor left. The cause tells
        # the reader this ending was that backstop, not a person's decision.
        action_input(%{terminal_cause: :cancelled_thread_deleted})

        actor_persister(:none)

        # Shared with the other triggers rather than this trigger's own `AshOban`
        # default queue (see `Lagrange.Engine.Gate`'s `:expire` trigger).
        queue(:trigger_convergence)

        worker_module_name(Lagrange.Engine.Run.AshOban.Worker.Abandoned)
        scheduler_module_name(Lagrange.Engine.Run.AshOban.Scheduler.Abandoned)
      end

      # The sweep that ends a run nothing can advance -- no open gate, no live
      # stage, no sandbox, no terminal state -- with `:stranded`. No `where:`: the
      # `:stranded` read states the whole filter.
      trigger :stranded do
        action(:strand)
        read_action(:stranded)

        list_tenants(
          {Lagrange.Engine.Tenants.WithWork, resource: Lagrange.Engine.Run, read: :stranded}
        )

        # No actor: nothing a person did ended this run. The `AshObanInteraction`
        # bypass above keeps this from filtering every run to nothing.
        actor_persister(:none)

        # The shared queue, for the same reason as the others.
        queue(:trigger_convergence)

        worker_module_name(Lagrange.Engine.Run.AshOban.Worker.Stranded)
        scheduler_module_name(Lagrange.Engine.Run.AshOban.Scheduler.Stranded)
      end

      # A stage whose lease nobody renewed is resumed from its
      # record, or, with its resumes spent, its run stranded. The read states
      # the whole filter, so no `where:`, as above.
      trigger :lapsed_stage do
        action(:settle_lapsed_stage)
        read_action(:lapsed_stages)

        list_tenants(
          {Lagrange.Engine.Tenants.WithWork, resource: Lagrange.Engine.Run, read: :lapsed_stages}
        )

        # No actor: the process that held the lease has exited, and nothing a
        # person did is being acted on.
        actor_persister(:none)

        queue(:trigger_convergence)

        worker_module_name(Lagrange.Engine.Run.AshOban.Worker.LapsedStage)
        scheduler_module_name(Lagrange.Engine.Run.AshOban.Scheduler.LapsedStage)
      end
    end
  end

  effects do
    effect(:record_rerun,
      on: [:admit],
      run: Effects.RecordRerun,
      when: &Effects.RecordRerun.on_thread?/1
    )

    effect(:restore_run,
      on: [:fail, :strand],
      run: Effects.RestoreRun,
      when: &Effects.RestoreRun.restorable?/1
    )

    effect(:record_terminal_wall,
      on: @terminal_actions,
      run: Effects.RecordTerminalWall,
      payload: &Effects.RecordTerminalWall.payload/2,
      when: &Effects.RecordTerminalWall.wall?/1
    )
  end

  # ⚠️ **Every state transition below carries `Lagrange.Resource.Changes.RequireState`
  # alongside `transition_state/1`, and none of them may drop it.**
  #
  # `AshStateMachine`'s guard does not settle a race (see `RequireState`): two
  # concurrent cancellations would both pass `transition_state` and each run a
  # full teardown.
  actions do
    # Admitted and waiting for capacity. Holds no queue slot, which is
    # why `:admitted` is outside the partial index above.
    create :admit do
      description("""
      Admits a run and leaves it waiting for capacity. It holds no queue
      slot yet, which is why `:admitted` sits outside the partial index.
      """)

      accept([
        :tenant_id,
        :thread_id,
        :project_id,
        :instruction,
        :starting_stage,
        :scope_snapshot,
        :message_id,
        :route,
        :route_decided_by,
        :route_reason,
        :route_facts,
        :origin,
        :experiment_arm_id,
        :pipeline,
        :executor_mode
      ])

      argument(:environment_id, :uuid)
      argument(:sandbox_ref, :string, constraints: [trim?: false])
      argument(:sandbox_provisioned_by_run?, :boolean)
      argument(:project_plan_id, :uuid)

      argument :budget_usd, :decimal do
        allow_nil?(true)
        constraints(min: 0)
      end

      change(Lagrange.Engine.Changes.SettlePipeline)
      change(Lagrange.Engine.Changes.SettleRoute)
      change(Lagrange.Engine.Changes.SettleBudget)
      validate(Lagrange.Engine.Validations.RunHome)
      validate(Lagrange.Engine.Validations.ExecutorMode)

      validate(
        {Lagrange.Engine.Validations.DeclaredBy,
         fields: [current_stage: :role, starting_stage: :role, failed_stage: :role]}
      )

      # An operator admits runs in its house tenant only.
      validate({Lagrange.Resource.Validations.HouseWorkOnly, field: :tenant_id})

      change(set_new_attribute(:admitted_at, &Lagrange.Engine.Clock.now/0))
      change(Lagrange.Engine.Changes.CaptureFromTenantDefault)
      change({Lagrange.Engine.Changes.SettleMessage, fate: :started})
      change(Lagrange.Engine.Changes.RecordSupplied)

      change({Lagrange.Engine.Changes.RecordRunArtifact, type: :product_plan},
        where: [present(:project_plan_id)]
      )

      change(Lagrange.Engine.Changes.ReserveEnvironment)
      change(Lagrange.Engine.Run.Changes.OpenTraceRoot)
      change(Lagrange.Engine.Run.Changes.RecordActor)
    end

    create :request do
      description("""
      Starts a run on a thread with an instruction: reads the thread, routes,
      admits and enqueues the first stage (`api/FR-002`). Studio and the API
      both start runs here.
      """)

      accept([])
      transaction?(false)

      argument :thread_id, :uuid do
        allow_nil?(false)
      end

      argument :instruction, :string do
        allow_nil?(false)
        constraints(trim?: true, allow_empty?: false)
      end

      argument :pipeline, :atom do
        allow_nil?(true)
      end

      change(set_attribute(:thread_id, arg(:thread_id)))
      change(set_attribute(:instruction, arg(:instruction)))
      change(set_attribute(:tenant_id, context(:tenant_id)))
      manual(Lagrange.Engine.Run.Request)
    end

    create :admit_house do
      description("""
      Admits a run of a pipeline with no conversation, with no thread or
      project, for an operator in their house tenant (`agents/FR-398`).
      """)

      accept([:tenant_id, :instruction, :pipeline, :route, :starting_stage, :scope_snapshot])

      change(Lagrange.Engine.Changes.SettlePipeline)
      change(Lagrange.Engine.Changes.SettleRoute)
      change(Lagrange.Engine.Changes.SettleBudget)
      validate({Lagrange.Engine.Validations.RunHome, house?: true})

      validate(
        {Lagrange.Engine.Validations.DeclaredBy,
         fields: [current_stage: :role, starting_stage: :role, failed_stage: :role]}
      )

      change(set_attribute(:origin, :house))
      change(set_new_attribute(:admitted_at, &Lagrange.Engine.Clock.now/0))
      change(Lagrange.Engine.Run.Changes.OpenTraceRoot)
    end

    create :admit_flow do
      description("""
      Admits a run of a flow, a pipeline with no conversation, with its
      input, in the caller's tenant (`agents/FR-464`). A `flow` step admits
      its child here with `parent_run_id` and `parent_policy`.
      """)

      accept([
        :tenant_id,
        :instruction,
        :pipeline,
        :route,
        :starting_stage,
        :scope_snapshot,
        :input,
        :parent_run_id,
        :parent_policy
      ])

      argument :subject, :term do
        description("The record the run is for, as `{resource, primary_key}` (`engine/FR-557`).")
      end

      change(Lagrange.Engine.Run.Changes.SetSubject)
      change(Lagrange.Engine.Run.Changes.SettleFlow)
      change(Lagrange.Engine.Changes.SettlePipeline)
      change(Lagrange.Engine.Changes.SettleRoute)
      change(Lagrange.Engine.Changes.SettleBudget)
      change(Lagrange.Engine.Run.Changes.PinSettings)
      validate({Lagrange.Engine.Validations.RunHome, flow?: true})

      validate(
        {Lagrange.Engine.Validations.DeclaredBy,
         fields: [current_stage: :role, starting_stage: :role, failed_stage: :role]}
      )

      change(set_attribute(:origin, :flow))
      change(Lagrange.Engine.Run.Changes.OpenTraceRoot)
      change(Lagrange.Engine.Run.Changes.RecordActor)
      change(set_new_attribute(:admitted_at, &Lagrange.Engine.Clock.now/0))
    end

    update :wait do
      description("""
      Parks a flow run at a `wait` step and releases its tenant slot. The
      step's checks are scheduled jobs; none holds a slot (`agents/FR-464`).
      """)

      require_atomic?(false)
      argument(:current_stage, Lagrange.Engine.Role)
      change({Lagrange.Resource.Changes.RequireState, state: :running})
      change(transition_state(:waiting))
      change(atomic_update(:current_stage, expr(^arg(:current_stage) || current_stage)))
      change(Lagrange.Engine.Changes.ReleaseTenantSlot)
    end

    update :wake do
      description("""
      Returns a waiting flow run to running once its wait is over, holding a
      tenant slot again if its pipeline takes one.
      """)

      require_atomic?(false)
      change({Lagrange.Resource.Changes.RequireState, state: :waiting})
      change(transition_state(:running))
      change(Lagrange.Engine.Changes.HoldTenantSlot)
    end

    update :start do
      description("""
      Starts an admitted run at its first role. The tenant slot was taken before
      this action ran; recording here that this run is the one holding it is what
      makes the counter reconcilable.
      """)

      require_atomic?(false)
      change({Lagrange.Resource.Changes.RequireState, state: :admitted})
      argument(:current_stage, Lagrange.Engine.Role)

      change(transition_state(:running))
      change(set_new_attribute(:started_at, &Lagrange.Engine.Clock.now/0))
      change(atomic_update(:current_stage, expr(^arg(:current_stage) || starting_stage)))
      # The slot itself was taken before this action ran -- see
      # `Lagrange.Engine.Admission` -- and this records that this run is the one
      # holding it, which is what makes the counter reconcilable.
      change(Lagrange.Engine.Changes.HoldTenantSlot)
      change(Lagrange.Engine.Changes.HoldEnvironment)
    end

    # ⚠️ Parking **releases** the tenant slot: a suspended run does not count
    # against the cap, which is why `executing_states/0` is `[:running]` alone.
    # `:resume` takes one back.
    update :park do
      description("""
      Suspends a run at a gate and releases its tenant slot. A suspended
      run does not count against the cap, which is why `:resume` has to
      take one back.
      """)

      require_atomic?(false)
      change({Lagrange.Resource.Changes.RequireState, state: :running})
      change(transition_state(:awaiting_input))
      change(Lagrange.Engine.Changes.ReleaseTenantSlot)
    end

    update :resume do
      description("""
      Returns a parked run to running and takes its tenant slot back.
      """)

      require_atomic?(false)
      change({Lagrange.Resource.Changes.RequireState, state: :awaiting_input})

      # A run resumed from a gate resumes **at the stage following** it, so where
      # it resumes is an input. `nil` carries on where it was parked.
      argument(:current_stage, Lagrange.Engine.Role)

      change(transition_state(:running))
      change(atomic_update(:current_stage, expr(^arg(:current_stage) || current_stage)))
      # Taken back by `Lagrange.Engine.Admission.occupy/2` before this ran, and
      # **not** subject to the cap -- see that function on why a person's
      # decision is not queued behind another thread's volume.
      change(Lagrange.Engine.Changes.HoldTenantSlot)
    end

    update :complete do
      description("""
      The successful end. Clears the current stage, stamps the
      termination, writes the terminal event inside this transaction, and releases
      the tenant slot.
      """)

      require_atomic?(false)

      # What the harness said about the ending, for the terminal event to carry.
      # `nil` when the platform decided the ending itself. Not stored on the row.
      argument :harness, :map do
        allow_nil?(true)
      end

      change({Lagrange.Resource.Changes.RequireState, state: :running})
      change(transition_state(:completed))
      change(set_attribute(:terminal_cause, :ok))
      change(set_attribute(:current_stage, nil))
      change(set_attribute(:terminated_at, &Lagrange.Engine.Clock.now/0))

      emit(Lagrange.Engine.Signals, :run_completed,
        dynamic?: true,
        description: "When the run completes, in its transaction (`engine/FR-559`)."
      )

      change({Lagrange.Engine.Run.Changes.EmitEnd, signal: :run_completed})
    end

    update :fail do
      description("""
      The failed end, carrying a required cause from a closed set. The
      cause is not defaulted: a default would be a generic error wearing a closed
      set's clothes, which is what `FR-081` rules out. Reachable from admitted,
      running, or awaiting input.
      """)

      require_atomic?(false)

      # Required, and not defaulted: a default would be a generic error wearing a
      # closed set's clothes.
      argument :terminal_cause, Lagrange.Engine.TerminalCause do
        allow_nil?(false)
      end

      argument(:failed_stage, Lagrange.Engine.Role)

      # What the harness said about the ending, for the terminal event to carry.
      # `nil` when the platform decided the ending itself. Not stored on the row.
      argument :harness, :map do
        allow_nil?(true)
      end

      # What the platform knew about the failure, for the terminal event and the
      # wall to carry. Not stored on the row.
      argument :detail, :map do
        allow_nil?(true)
      end

      # ⚠️ `Ash.Type.Enum` has no `one_of`, so the one value `:fail` does not take
      # is refused here. See the validation's moduledoc.
      validate(Lagrange.Engine.Run.Validations.NotASuccess)

      change(
        {Lagrange.Resource.Changes.RequireState,
         state: [:admitted, :running, :awaiting_input, :waiting]}
      )

      change(transition_state(:failed))
      change(atomic_update(:terminal_cause, expr(^arg(:terminal_cause))))
      change(atomic_update(:failed_stage, expr(^arg(:failed_stage) || current_stage)))
      change(set_attribute(:terminated_at, &Lagrange.Engine.Clock.now/0))

      emit(Lagrange.Engine.Signals, :run_failed,
        dynamic?: true,
        description: "When the run fails, in its transaction (`engine/FR-559`)."
      )

      change({Lagrange.Engine.Run.Changes.EmitEnd, signal: :run_failed})
    end

    action :compensate, :map do
      description("""
      Undoes, as the caller, the steps a run whose person left kept done: those
      its failure detail lists under `compensation_pending`, newest first, each
      once. Answers the detail with the steps undone under `compensated`, and
      refuses a caller who is not a member of the run's tenant (`engine/FR-571`).
      """)

      argument :run_id, :uuid do
        allow_nil?(false)
      end

      run(Lagrange.Engine.Flow.LeftWork)
    end

    update :cancel do
      description("""
      The cancelled end, carrying which of the three cancellations it
      was: by a person, by the tenant going inactive, or by the thread being
      deleted. Reachable from admitted, running, or awaiting input.
      """)

      require_atomic?(false)

      argument :terminal_cause, Lagrange.Engine.TerminalCause do
        allow_nil?(false)
      end

      # The three cancellations are derived from the vocabulary. See the
      # validation's moduledoc.
      validate(Lagrange.Engine.Run.Validations.OnlyACancellation)

      change(
        {Lagrange.Resource.Changes.RequireState,
         state: [:admitted, :running, :awaiting_input, :waiting]}
      )

      change(transition_state(:cancelled))
      change(atomic_update(:terminal_cause, expr(^arg(:terminal_cause))))
      change(set_attribute(:terminated_at, &Lagrange.Engine.Clock.now/0))

      emit(Lagrange.Engine.Signals, :run_cancelled,
        dynamic?: true,
        description: "When the run is cancelled, in its transaction (`engine/FR-559`)."
      )

      change({Lagrange.Engine.Run.Changes.EmitEnd, signal: :run_cancelled})
    end

    update :reroute do
      description("""
      Stops a quick change the person asked to plan fully, through the cancel path, with cause `rerouted`.
      The run for the same sentence on `app_feature` is started by the caller.
      """)

      require_atomic?(false)

      change(
        {Lagrange.Resource.Changes.RequireState,
         state: [:admitted, :running, :awaiting_input, :waiting]}
      )

      change(transition_state(:cancelled))
      change(set_attribute(:terminal_cause, :rerouted))
      change(set_attribute(:terminated_at, &Lagrange.Engine.Clock.now/0))

      emit(Lagrange.Engine.Signals, :run_cancelled,
        dynamic?: true,
        description:
          "When the run is cancelled to be rerouted, in its transaction (`engine/FR-559`)."
      )

      change({Lagrange.Engine.Run.Changes.EmitEnd, signal: :run_cancelled})
    end

    # The sweep's write, paired with the read above: `:stranded` says which rows,
    # this says what happens to them.
    #
    # ⚠️ `RequireState` settles the window between the sweep's read and this
    # update, in which a gate is answered, a stage ends or a cancel arrives.
    update :strand do
      description("""
      The swept end: a run in a non-terminal state that nothing could advance
      any longer, ended by the platform rather than by anything that happened
      to the work. The cause is fixed at `:stranded` and is not an argument --
      a caller choosing it could strand a run for a reason the sweep never
      observed.
      """)

      require_atomic?(false)

      change(
        {Lagrange.Resource.Changes.RequireState,
         state: [:admitted, :running, :awaiting_input, :waiting]}
      )

      change(transition_state(:failed))
      change(set_attribute(:terminal_cause, :stranded))
      change(set_attribute(:terminated_at, &Lagrange.Engine.Clock.now/0))
      change(Lagrange.Engine.Changes.LogStrand)

      emit(Lagrange.Engine.Signals, :run_failed,
        dynamic?: true,
        description: "When the sweep strands the run, in its transaction (`engine/FR-559`)."
      )

      change({Lagrange.Engine.Run.Changes.EmitEnd, signal: :run_failed})
    end

    update :expire do
      description("""
      The expired end: a run awaiting input whose gate deadline passed.
      Reachable from no other state.
      """)

      require_atomic?(false)
      change({Lagrange.Resource.Changes.RequireState, state: :awaiting_input})
      change(transition_state(:expired))
      change(set_attribute(:terminal_cause, :gate_expired))
      change(set_attribute(:terminated_at, &Lagrange.Engine.Clock.now/0))

      emit(Lagrange.Engine.Signals, :run_expired,
        dynamic?: true,
        description:
          "When the run expires, in its transaction, after its gate expired (`engine/FR-559`)."
      )

      change({Lagrange.Engine.Run.Changes.EmitEnd, signal: :run_expired})
    end

    # The run moves to the next role. Not a state-machine
    # transition -- the run was `:running` before the handoff and is `:running`
    # after it, and a state per role would make `state` answer two questions.
    #
    # ⚠️ `RequireState` even though nothing transitions: a run cancelled after
    # its stage closed must not be advanced into a stage it will never run.
    update :advance do
      description("""
      Moves the run to the next role. Not a state transition,
      because the run is `:running` before the handoff and after it, and a state per
      role would make `state` answer two questions. The state guard still matters: a
      run cancelled during the handoff must not be advanced onto a stage it will
      never execute.
      """)

      require_atomic?(false)

      argument :current_stage, Lagrange.Engine.Role do
        allow_nil?(false)
      end

      change({Lagrange.Resource.Changes.RequireState, state: :running})
      change(atomic_update(:current_stage, expr(^arg(:current_stage))))

      # Resumes are counted per stage: the next stage starts
      # with its whole allowance. Atomic, because the loaded run may say 0.
      change(atomic_update(:stage_resumes, expr(0)))
    end

    # Records that everything this run held has been let go.
    #
    # ⚠️ Not a transition: the state is terminal already, and release is
    # bookkeeping alongside the end, not a fifth end.
    #
    # ⚠️ No guard against a second call: every release step tolerates absence,
    # and a guard would give the release retry a way to fail.
    update :release do
      description("""
      Records that everything the run held has been let go. Not a state
      transition: the run's state is already terminal and must not change again, and
      a fifth state meaning "cancelled and tidied up" would make every reader of
      `state` ask two questions to answer one. Safe to call twice, deliberately,
      because every release step tolerates absence and a guard here would give the
      retry a way to fail.
      """)

      accept([])

      # `ReleaseHeldResources` is `{:not_atomic, ...}`, so this action falls back to
      # the non-atomic executor, as `:cancel` does.
      require_atomic?(false)

      # The one thing that is guarded. Releasing a run that is still live would
      # destroy the sandbox out from under a running stage, and the caller that
      # did it would see success.
      validate(attribute_in(:state, @terminal_states),
        message: "a run releases its resources only after it has ended"
      )

      change(Lagrange.Engine.Changes.ReleaseHeldResources)
    end

    update :note_events_archived do
      description("""
      Records that this run's events were archived and compacted. Not part of
      the domain's public interface.
      """)

      accept([])
      change(set_attribute(:events_archived_at, &Lagrange.Engine.Clock.now/0))
    end
  end

  # The terminal tail: what every ending does, stated once, so a new ending
  # cannot forget a line and leak a slot or a lease.
  #
  # ⚠️ Order is behaviour: after each action's own changes, in this order,
  # the terminal event, the slot, the invocation, the directives.
  #
  # ⚠️ `ReleaseHeldResources` runs last, for `:cancel`, `:reroute` and
  # `:strand` only, `after_transaction`: it lets go of queued jobs, agent
  # processes, the open gate and the sandbox, and cannot fail the transition.
  #
  # ⚠️ `tail_of:` keeps every other update atomic; see `TerminalTail`.
  changes do
    change({Lagrange.Engine.Changes.EmitTerminalEvent, tail_of: @terminal_actions},
      where: [action_is(@terminal_actions)]
    )

    change({Lagrange.Engine.Changes.ReleaseTenantSlot, tail_of: @terminal_actions},
      where: [action_is(@terminal_actions)]
    )

    change({Lagrange.Engine.Changes.ReapInvocation, tail_of: @terminal_actions},
      where: [action_is(@terminal_actions)]
    )

    change({Lagrange.Engine.Changes.AbandonDirectives, tail_of: @terminal_actions},
      where: [action_is(@terminal_actions)]
    )

    change({Lagrange.Engine.Changes.ReleaseHeldResources, tail_of: [:cancel, :reroute, :strand]},
      where: [action_is([:cancel, :reroute, :strand])]
    )

    # A run that ends for any reason holds no stage lease, so
    # no sweep can resume a terminal run.
    change(Lagrange.Engine.Changes.ReleaseStageLease, where: [action_is(@terminal_actions)])

    change({Lagrange.Engine.Changes.LeaveEnvironment, tail_of: @terminal_actions},
      where: [action_is(@terminal_actions)]
    )

    # `agents/FR-468`: a child's ending signals its parent, and a parent that
    # stops for good stops its `:cancel` children, both after the commit.
    change({Lagrange.Engine.Run.Changes.NotifyParent, tail_of: @terminal_actions},
      where: [action_is(@terminal_actions)]
    )

    change(
      {Lagrange.Engine.Run.Changes.CancelChildren,
       tail_of: [:complete, :fail, :cancel, :reroute, :strand]},
      where: [action_is([:complete, :fail, :cancel, :reroute, :strand])]
    )
  end

  validations do
    validate(
      {Lagrange.Engine.Validations.DeclaredBy,
       fields: [current_stage: :role, starting_stage: :role, failed_stage: :role]},
      on: [:update]
    )
  end
end
