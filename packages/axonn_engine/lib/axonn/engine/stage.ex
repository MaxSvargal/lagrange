defmodule Axonn.Engine.Stage do
  @moduledoc """
  One role's execution within a run.

  A row rather than a field on the run: every executed role's inputs, outputs
  and outcome stay recoverable after the run ends, and the Coder can run more
  than once.

  ## The handoff is `input`

  The successor's input is stored **on the successor's row**, so a resumed or
  replayed stage receives byte-identical input; reading the predecessor's
  `output` would agree only until the predecessor is re-run.

  ## A failed self-check may not proceed

  Enforced as a validation on `:finish`, not as an ordering convention.

  ## A resumed run does not redo work it finished

  A present `plan` and non-`nil` `self_check` **are** the idempotence key.
  `identity :one_attempt_per_role` makes that trustworthy: without it a resumed
  run could insert a second row for the same `(run, role, pass, attempt)`.
  """
  use Ash.Resource,
    domain: Axonn.Engine,
    data_layer: AshPostgres.DataLayer,
    fragments: [Axonn.Resource.PlatformRepo],
    extensions: [Axonn.Resource, Axonn.Resource.OperatorAccess],
    authorizers: [Ash.Policy.Authorizer]

  alias Axonn.Engine.Run

  postgres do
    table("engine_stages")

    # Role performance reads stages by the period they
    # started in.
    custom_indexes do
      index([:started_at])

      index([:role, "inserted_at DESC"],
        name: "engine_stages_role_inserted_at_desc",
        concurrently: true
      )

      index([:manifest_digest],
        name: "engine_stages_by_manifest_digest",
        where: "manifest_digest IS NOT NULL",
        concurrently: true
      )
    end
  end

  # Isolated through the run (`run.tenant_id == ^context(:tenant_id)`), not a
  # column of its own; the verifier recognises that form.
  tenant_isolation do
    isolated?(true)
  end

  tenant_content do
    key(:tenant_id)
    from(:run)
    removed_with(:run)
  end

  policies do
    # The platform-admin bypass, reachable only by an actor that names itself an
    # admin, is prepended by `Axonn.Resource.OperatorAccess`.
    policy action_type(:read) do
      authorize_if(expr(run.tenant_id == ^context(:tenant_id)))
    end

    policy action_type(:create) do
      authorize_if(
        {Axonn.Scope.Checks.OwnsParent,
         parent: Axonn.Engine.Run, attribute: :run_id, two_sided?: false}
      )
    end

    # The platform's figures are for the platform admin,
    # whom the bypass above lets through. A tenant is refused rather than
    # shown its own slice: this is not a tenant screen.
    policy action([:role_performance, :stage_performance]) do
      forbid_if(always())
    end

    policy action_type([:update, :destroy]) do
      authorize_if(expr(run.tenant_id == ^context(:tenant_id)))
    end
  end

  attributes do
    attribute :tenant_id, :uuid do
      writable?(false)
      allow_nil?(false)
    end

    uuid_v7_primary_key(:id)

    # ⚠️ No literal list of roles: `constraints(one_of: ...)` accepts a literal
    # and an accessor call alike, so no test could tell the rule from its breach.
    #
    # `Axonn.Engine.Role` is the vocabulary, carrying the order
    # `Axonn.Engine.Pipeline.role_after/1` reads and the text a person sees.
    attribute :role, Axonn.Engine.Role do
      allow_nil?(false)
      public?(true)
    end

    # Which pass of a role this stage runs (`agents/FR-268`): the planner's
    # `:brief` or `:settle`. `nil` for a role with one row in
    # `Axonn.Engine.Pipeline.stages/0`, and for a stage recorded before passes
    # existed, which `Pipeline.stage_for/1` reads as the role's first row.
    attribute :pass, Axonn.Engine.Pass do
      public?(true)
    end

    # The Coder<->Verifier loop increments it.
    attribute :attempt, :integer do
      allow_nil?(false)
      public?(true)
      default(1)
      constraints(min: 1)
    end

    # The harness session this stage's invocation was launched with
    # (`--session-id`, preset by `Axonn.ModelAccess.Cli.Args`). Nullable: a stage
    # exists before its invocation, and a backend without sessions leaves it nil.
    attribute(:model_session_id, :string, public?: true)

    # The session the harness announced on the `init` line of this stage's latest
    # invocation; this, not `model_session_id`, is what a continuation resumes:
    # a stage stopped while planning never launched `model_session_id`, and
    # `--resume` on it fails.
    #
    # ⚠️ Written on the `init` line, while the invocation is open: restarts,
    # kills and parks end it before the terminal line.
    #
    # Nullable, read as "nothing to resume": launching fresh is the honest answer.
    attribute(:harness_session_id, :string, public?: true)

    # Section name to a digest of what this stage's session was last sent
    # under it, so a resumed turn is sent only what changed.
    # `"directives"` holds one digest per directive delivered.
    #
    # Nullable, read as "the session's content is unknown": the resumed turn
    # is sent every section, as a fresh one is.
    attribute(:sent_sections, :map, public?: true)

    # ⚠️ Deliberately NOT `attempt`: a continuation is the SAME attempt.
    # Counting it would spend the Coder<->Verifier retry budget
    # on succeeding work, so this loop leaves `attempt` alone.
    attribute :continuations, :integer do
      allow_nil?(false)
      public?(true)
      default(0)
      constraints(min: 0)
    end

    # Recorded, not read from wherever the predecessor happened to leave it.
    attribute(:input, :map, public?: true, default: %{})
    attribute(:output, :map, public?: true)

    # Produced before any execution step.
    attribute(:plan, :map, public?: true)

    attribute :self_check, :atom do
      public?(true)
      constraints(one_of: [:passed, :failed])
    end

    attribute(:self_check_detail, :map, public?: true)

    # The same vocabulary as `Run.terminal_cause`, from the same module.
    attribute :outcome, Axonn.Engine.TerminalCause do
      public?(true)
    end

    # What this stage ran with, keyed by call (`plan`, `execute`, `repair`),
    # and the digest of its configured fields (`Axonn.Engine.Manifest`).
    # Nullable: a stage recorded before `agents/FR-290` reads as
    # "no configuration".
    attribute(:manifest, :map, public?: true)
    attribute(:manifest_digest, :string, public?: true)

    # A coder stage's size facts (`agents/FR-289`), from
    # `Axonn.Engine.Size`. Nil on other roles.
    attribute(:size, :map, public?: true)

    # The account: what the harness reported about this stage, summed per
    # invocation by `Axonn.Engine.Changes.RecordInvocation`. Typed columns, not a
    # map, so `Performance.Stages` aggregates them in SQL. Nil until the
    # first invocation reports.
    attribute(:input_tokens, :integer, public?: true)
    attribute(:output_tokens, :integer, public?: true)
    attribute(:cache_read_tokens, :integer, public?: true)
    attribute(:cache_write_tokens, :integer, public?: true)
    attribute(:cost_usd, :decimal, public?: true)
    attribute(:turns, :integer, public?: true)
    attribute(:tool_calls, :integer, public?: true)
    attribute(:duration_ms, :integer, public?: true)

    # True once any invocation of the stage ended without a `result` line:
    # the figures above are then a floor, not the whole.
    attribute(:unreported, :boolean, public?: true)

    # Session id to the cumulative cost and turns the harness last reported
    # for it, written before `engine_invocations`; read by
    # `RecordInvocation` as a session's earlier figures, never written.
    attribute(:account_sessions, :map, public?: false)

    attribute(:started_at, :utc_datetime_usec, public?: true)
    attribute(:finished_at, :utc_datetime_usec, public?: true)

    # A flow's step (`agents/FR-461`–`FR-468`): which kind of step this row
    # records, the item a `map` child ran, when a `wait` is next checked and
    # when it gives up, and how many times it was checked. A map stage counts
    # the children it dispatched in `checks`.
    attribute :step_kind, :atom do
      allow_nil?(false)
      default(:step)
      public?(true)
      constraints(one_of: [:step, :map, :wait, :flow])
    end

    attribute(:item, :integer, public?: true)
    attribute(:wake_at, :utc_datetime_usec, public?: true)
    attribute(:deadline_at, :utc_datetime_usec, public?: true)

    attribute :checks, :integer do
      allow_nil?(false)
      default(0)
      public?(true)
      constraints(min: 0)
    end

    attribute(:key, :string, public?: true)
    attribute(:reused_from_stage_id, :uuid, public?: true)

    # A flow step a rollback left behind (`agents/FR-478`), the variant a
    # `variants:` step ran (`agents/FR-479`), and the provider job a step
    # waits on (`agents/FR-480`).
    attribute(:stale_at, :utc_datetime_usec, public?: true)
    attribute(:variant, :integer, public?: true)
    attribute(:job_ref, :string, public?: true)

    # The stage's open reservations against its run's budget: what a
    # reclaimed lease settles in full (`metering/FR-034`).
    attribute :reserved_usd, :decimal do
      allow_nil?(false)
      default(Decimal.new(0))
      public?(true)
      constraints(min: 0)
    end

    # The last call's estimate and how it was reached (`agents/FR-424`):
    # string keys, `estimate_usd` and `reservation_usd` among them.
    attribute(:estimate_basis, :map, public?: true)

    create_timestamp(:inserted_at)
    update_timestamp(:updated_at)
  end

  relationships do
    belongs_to :run, Run do
      allow_nil?(false)
      public?(true)
      attribute_writable?(true)
    end

    # The walls this stage hit (`agents/FR-291`).
    has_many :walls, Axonn.Engine.RunWall do
      destination_attribute(:stage_id)
      public?(true)
    end
  end

  actions do
    action :role_performance, {:array, :map} do
      description("""
      Per role and group of the split, p50 and p95 of the
      duration of stages started in `[from, to)`, and the retry rate. Rates
      of an empty group are nil, never 0.0. See `Axonn.Engine.Performance`.
      """)

      argument(:from, :utc_datetime_usec, allow_nil?: false)
      argument(:to, :utc_datetime_usec, allow_nil?: false)
      argument(:split, :atom, constraints: [one_of: Axonn.Engine.Performance.splits()])
      argument(:include_replays, :boolean, allow_nil?: false, default: false)

      run(Axonn.Engine.Performance.Roles)
    end

    action :stage_performance, {:array, :map} do
      description("""
      Per role, and per manifest digest within a role when `split` is
      `:manifest`, the figures of the stages started in `[from, to)`:
      duration, tokens, cost, turns and tool calls per stage, the wall rate
      and the tools most called. Figures of an empty group are nil, never 0.
      See `Axonn.Engine.Performance.Stages`.
      """)

      argument(:from, :utc_datetime_usec, allow_nil?: false)
      argument(:to, :utc_datetime_usec, allow_nil?: false)
      argument(:split, :atom, constraints: [one_of: [:manifest]])
      argument(:include_replays, :boolean, allow_nil?: false, default: false)
      argument(:pipeline, Axonn.Engine.PipelineName)

      run(Axonn.Engine.Performance.Stages)
    end

    read :read do
      description("Every stage the caller's tenant can see.")
      primary?(true)
    end

    read :for_run do
      description("""
      Every stage of one run, oldest first.
      """)

      argument :run_id, :uuid do
        allow_nil?(false)
      end

      filter(expr(run_id == ^arg(:run_id)))
      prepare(build(sort: [inserted_at: :asc, id: :asc]))
    end

    read :lacking_invocations do
      description("""
      Stages after `after_id`, by id, holding an account figure in a column
      with no invocation (`agents/FR-436`).
      """)

      argument(:after_id, :uuid)
      argument(:limit, :integer, default: 5_000)

      filter(
        expr(
          (is_nil(^arg(:after_id)) or id > ^arg(:after_id)) and
            (not is_nil(input_tokens) or not is_nil(output_tokens) or
               not is_nil(cache_read_tokens) or not is_nil(cache_write_tokens) or
               not is_nil(cost_usd) or not is_nil(turns) or not is_nil(tool_calls) or
               not is_nil(duration_ms)) and
            not exists(Axonn.Engine.Invocation, stage_id == parent(id))
        )
      )

      prepare(fn query, _context ->
        query
        |> Ash.Query.sort(id: :asc)
        |> Ash.Query.limit(query.arguments[:limit] || 5_000)
      end)
    end

    create :begin do
      description("""
      Opens a stage for one role's attempt and stamps `started_at`.
      """)

      accept([:run_id, :role, :pass, :attempt, :input])
      argument(:key, :string, allow_nil?: true)
      change(set_attribute(:key, arg(:key)))
      change(set_new_attribute(:started_at, &Axonn.Engine.Clock.now/0))

      # Minted here: `--session-id` assigns the id BEFORE launch, so the row names
      # the session while the invocation runs, for continuations, interrupts and
      # operators.
      #
      # `set_new_attribute`, so a caller-supplied id is kept.
      change(set_new_attribute(:model_session_id, &Ash.UUID.generate/0))
    end

    create :open do
      description("""
      Opens a stage the way `:begin` does; the name the engine's contract
      uses for a row of the run's own pipeline (`agents/FR-394`).
      """)

      accept([:run_id, :role, :pass, :attempt, :input])
      change(set_new_attribute(:started_at, &Axonn.Engine.Clock.now/0))
      change(set_new_attribute(:model_session_id, &Ash.UUID.generate/0))
    end

    create :record_step do
      description("""
      Records one flow step: a settled step with its output, or an open
      `map`, `wait` or `flow` step its later jobs settle (`agents/FR-466`).
      """)

      accept([
        :run_id,
        :role,
        :attempt,
        :input,
        :outcome,
        :step_kind,
        :item,
        :wake_at,
        :deadline_at,
        :checks,
        :started_at,
        :finished_at,
        :key,
        :reused_from_stage_id,
        :variant
      ])

      argument(:output, :map)
      change(Axonn.Engine.Changes.RecordStageProducts)
    end

    update :mark_stale do
      description("Marks a flow step stale after a rollback upstream of it (`agents/FR-478`).")
      accept([])
      change(set_attribute(:stale_at, &Axonn.Engine.Clock.now/0))
    end

    update :record_job do
      description("Records the provider job an open flow step waits on (`agents/FR-480`).")
      accept([])
      argument(:job_ref, :string, allow_nil?: false)
      change(set_attribute(:job_ref, arg(:job_ref)))
    end

    update :settle_step do
      description("""
      Settles or re-schedules an open flow step: a `map` stage as its
      children finish, a `wait` stage on each check.
      """)

      accept([:input, :outcome, :finished_at, :checks, :wake_at, :deadline_at])
      require_atomic?(false)
      argument(:output, :map)
      change(Axonn.Engine.Changes.RecordStageProducts)
    end

    update :record_estimate do
      description("Records a call's estimate and the basis it was reached on.")
      require_atomic?(false)
      accept([])

      argument :amount_usd, :decimal do
        allow_nil?(false)
        constraints(min: 0)
      end

      argument :basis, :map do
        allow_nil?(false)
      end

      change(Axonn.Engine.Changes.RecordEstimate)
    end

    update :hold_reservation do
      description("Adds a call's reservation to the stage's open reservations.")
      require_atomic?(true)
      accept([])

      argument :amount_usd, :decimal do
        allow_nil?(false)
        constraints(min: 0)
      end

      change(atomic_update(:reserved_usd, expr(reserved_usd + ^arg(:amount_usd))))
    end

    update :release_reservation do
      description("Takes a settled call's reservation off the stage's open reservations.")
      require_atomic?(true)
      accept([])

      argument :amount_usd, :decimal do
        allow_nil?(false)
        constraints(min: 0)
      end

      change(
        atomic_update(
          :reserved_usd,
          expr(
            if reserved_usd - ^arg(:amount_usd) < 0 do
              0
            else
              reserved_usd - ^arg(:amount_usd)
            end
          )
        )
      )
    end

    update :hold_lease do
      description("Records `holder`'s lease on the stage's run until `expires_at`.")
      require_atomic?(false)

      argument :holder, :string do
        allow_nil?(false)
      end

      argument :expires_at, :utc_datetime_usec do
        allow_nil?(false)
      end

      change(Axonn.Engine.Changes.HoldStageLease)
    end

    update :continue do
      description("""
      Counts one continuation of this stage against the same attempt, and
      re-records the input the resumed invocation is built from.

      `input` is accepted because a continuation is a boundary a person's
      sentence can be delivered at: the directives taken for
      this turn are folded into the row in the same transaction as the count,
      so a continuation that rolls back leaves them pending.
      """)

      accept([:input])

      change(atomic_update(:continuations, expr(continuations + 1)))
    end

    update :record_harness_session do
      description("""
      Records the session the harness announced it is running under, so a
      continuation resumes a conversation that exists.
      """)

      accept([:harness_session_id])
    end

    update :record_sent_sections do
      description("""
      Records a digest of each prompt section the stage's session was sent,
      so a resumed turn is sent only what the session lacks.
      """)

      accept([:sent_sections])
    end

    update :record_manifest do
      description("""
      Records what the stage ran with for one call, and the digest over
      every call recorded so far. Written by `Axonn.Engine.Manifest.record/2`.
      """)

      accept([:manifest, :manifest_digest])
    end

    update :record_account do
      description("""
      Records one executor call as an `Axonn.Engine.Invocation` row and adds
      its share to the stage's account. A call with no `result` line marks
      the stage `unreported`.
      """)

      # ⚠️ Not atomic: a resumed session reports cumulative cost and turns,
      # so the change reads the session's last figure and adds the delta.
      # Safe, because a stage's invocations run one after another.
      require_atomic?(false)

      argument(:reported, :boolean, allow_nil?: false, default: true)
      argument(:session_id, :string)
      argument(:input_tokens, :integer)
      argument(:output_tokens, :integer)
      argument(:cache_read_tokens, :integer)
      argument(:cache_write_tokens, :integer)
      argument(:cost_usd, :decimal)
      argument(:turns, :integer)
      argument(:assistant_messages, :integer)
      argument(:tool_calls, :integer)
      argument(:duration_ms, :integer)
      # Tool name to the calls this invocation made of it.
      argument(:tools, :map)
      # One executor call's report, in place of the figures above.
      argument(:report, :map)

      change(Axonn.Engine.Changes.RecordInvocation)
    end

    update :record_plan do
      description("""
      Stores the plan the role produced for this stage.
      """)

      accept([])
      require_atomic?(false)
      argument(:plan, :map)
      change(Axonn.Engine.Changes.RecordStageProducts)
    end

    update :record_self_check do
      description("""
      Stores the role's own verdict on its output, and the detail behind it.
      """)

      accept([:self_check])
      require_atomic?(false)
      argument(:self_check_detail, :map)
      change(Axonn.Engine.Changes.RecordStageProducts)
    end

    update :record_size do
      description("""
      Stores a coder stage's size facts: its steps, files, schema change,
      the request's pages and plan items, and the files it touched.
      """)

      accept([])
      require_atomic?(false)
      argument(:size, :map)
      change(Axonn.Engine.Changes.RecordStageProducts)
    end

    update :finish do
      description("""
      Closes the stage with its output and outcome, stamping `finished_at`.
      """)

      accept([:outcome])
      argument(:output, :map)
      argument(:plan, :map)
      argument(:self_check_detail, :map)
      require_atomic?(false)
      change(set_attribute(:finished_at, &Axonn.Engine.Clock.now/0))
      change(Axonn.Engine.Changes.RecordArtifacts)
    end

    update :finish_reused do
      description("""
      Closes the stage `:ok` with the output of the stage whose artifacts it
      reuses, naming that stage (`agents/FR-406`).
      """)

      accept([])
      argument(:output, :map)
      argument(:reused_from_stage_id, :uuid, allow_nil?: false)
      require_atomic?(false)
      change(set_attribute(:reused_from_stage_id, arg(:reused_from_stage_id)))
      change(set_attribute(:outcome, :ok))
      change(set_attribute(:finished_at, &Axonn.Engine.Clock.now/0))
      change({Axonn.Engine.Changes.RecordArtifacts, reused?: true})
    end
  end

  identities do
    # ⚠️ No `pre_check_with`: its `eager_validate_identities` hook breaks atomic
    # updates with `MustBeAtomic`. The database enforces this.
    #
    # `pass` is part of it: the planner's two passes are two rows of one role
    # on the same attempt. `nils_distinct?: false`, so a role with one pass
    # still has one row per attempt.
    identity(:one_attempt_per_role, [:run_id, :role, :pass, :attempt, :item, :variant],
      nils_distinct?: false
    )
  end

  validations do
    validate({Axonn.Engine.Validations.DeclaredBy, fields: [role: :role]})
    # A stage whose self-check failed has one legal ending, and it is
    # not a successful one.
    validate attribute_equals(:outcome, :self_check_failed) do
      where([attribute_equals(:self_check, :failed), present(:outcome)])

      message("a stage whose self-check failed cannot finish with any other outcome (007-FR-022)")
    end
  end
end
