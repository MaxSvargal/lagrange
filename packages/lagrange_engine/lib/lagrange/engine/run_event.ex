defmodule Lagrange.Engine.RunEvent do
  @moduledoc """
  A run's durable, ordered history.

  `Lagrange.Engine.Events` is live fan-out only, so post-run recovery and history
  for a mid-run joiner are served here. This row is the emission, not a copy.

  1. **Append-only.** No destroy action, and one update: `:compact`, which
     cuts a finished run's file bodies once they are archived
     (`Lagrange.Engine.RunArchive`, `agents/FR-431`).
  2. **Exactly one `:terminal` per run**, by a partial unique index: a view that
     never receives one shows the run in progress forever.
  3. **`seq` is gapless and monotonic per run**, allocated by
     `Lagrange.Engine.Changes.EmitRunEvent` under the run row's lock and checked by
     the `(run_id, seq)` identity, so a subscriber can drop replay/live duplicates.

  ## Transcript kinds

  A `:tool_call` carries a `status` from a closed set
  (`Lagrange.Engine.RunEvent.Validations.TranscriptPayload`), so a failed call stays
  distinct from a successful empty one:

  | The call | `status` | `result` |
  |---|---|---|
  | issued, outcome not in yet | `"invoked"` | absent |
  | returned nothing, successfully | `"ok"` | present, and may be `""`, `null`, `[]` |
  | failed | `"error"` | present, carrying the failure |

  A tool result is a later `:tool_call` emission with the same `tool_use_id`.
  `:model_output` requires non-empty `text` and promises no token granularity.

  An event re-emitted under a stable id replaces the row a renderer shows
  (the product's transcript); each emission still gets its own
  `seq`. A re-emission without the id appends.
  """
  @moduledoc tier: :public
  use Ash.Resource,
    domain: Lagrange.Engine,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource, Lagrange.Resource.OperatorAccess]

  alias Lagrange.Engine.Run

  # The port contract's *Events* table plus `:gate_decided`, as a closed set: a
  # string kind collapses into whatever the first careless caller writes.
  #
  # ⚠️ A kind the contract's table does not list yet belongs in the recorded gap
  # in `EventKindTest`.
  #
  # `:handoff` says what a stage was handed; `:stage_started` says what ran.
  # Model prose never goes into `:plan` or `:self_check`, which carry
  # platform-composed artefacts, the opposite safety class.
  @kinds [
    :plan,
    :self_check,
    :stage_started,
    :handoff,
    :stage_finished,
    :gate_opened,
    :gate_decided,
    :verification_attempt,
    :model_output,
    :tool_call,
    :harness_event,
    :page_set_bound_raised,
    :check_judged,
    :stage_skipped,
    :tool_withheld,
    :phase_changed,
    :dropped_acceptance_test,
    :run_restored,
    :declaration_read_as,
    :step_compensated,
    :signal_received,
    :compensation_failed,
    :artifact_recorded,
    :terminal
  ]

  # `:artifact_recorded` announces an artifact once its row committed
  # (`agents/FR-460`): `artifact_id` and `type`, on the producing stage.

  # `:step_compensated` names the step a failed flow undid (`agents/FR-463`):
  # `step`. `:compensation_failed` names one that could not be undone, with
  # `step` and `reason`. `:signal_received` is a signal a flow run was sent
  # (`agents/FR-465`): `name` and `payload`.

  # `:declaration_read_as` says a stored retired declaration was read as the
  # one it names (`agents/FR-395`): `pipeline`, `from` and `to`.

  # `:dropped_acceptance_test` says the Verifier upheld the Coder's objection
  # to one of the Planner's acceptance tests (`agents/FR-313`): `path` and
  # `reason`. The file is deleted, and later proofs do not restore it.

  # `:run_restored` says what restoring a failed run did (`agents/FR-335`):
  # `outcome` (`restored` or `left`), `ref`, and `commit` or `reason` and `paths`.

  # `:stage_skipped` was written by the retired planner switch; older runs
  # keep their rows, and nothing reads them.

  # `:tool_withheld` says a launch went without a tool its profile granted
  # (`model-access/FR-030`): `tool` and `reason`. Not a `tool_refused` wall:
  # the tool was never offered.

  # `:harness_event` carries the harness's own lifecycle (a session opened, a retry
  # waited out, a context window compacted), so a quiet stretch in the transcript is
  # accounted for. A kind rather than a property: no phase, no stage prose, no merge.
  #
  # ⚠️ Not model output, and never folded into `:model_output`: that carries text
  # the model produced, the opposite safety class to platform-authored strings.

  # `:check_judged` says one declared check judged one stage (`agents/FR-410`):
  # `stage_id` (`nil` for a precondition, judged before its stage row exists),
  # `check`, `verdict` (`passed`, `failed` or `not_run`), `blocking`,
  # `artifact_id`, `duration_ms`, and the `report` or `reason`.

  @doc """
  The event kinds: the engine's, then those the registered pipelines' checks
  declare they record.
  """
  @spec kinds() :: [atom()]
  def kinds, do: @kinds ++ (Lagrange.Engine.Pipelines.event_kinds() -- @kinds)

  postgres do
    table("engine_run_events")

    custom_indexes do
      index([:run_id],
        name: "engine_run_events_one_terminal_per_run",
        unique: true,
        where: "kind = 'terminal'",
        message: "this run has already emitted its terminal event"
      )

      index([:inserted_at],
        name: "engine_run_events_compensation_failed_recent",
        where: "kind = 'compensation_failed'",
        concurrently: true
      )

      index([:run_id, :inserted_at],
        name: "engine_run_events_run_id_inserted_at_index",
        concurrently: true
      )

      index([:stage_id],
        name: "engine_run_events_tool_calls_by_stage",
        where: "kind = 'tool_call'",
        concurrently: true
      )

      index([:run_id, "(payload->>'tool_use_id')"],
        name: "engine_run_events_tool_call_by_use_id",
        where: "kind = 'tool_call'",
        concurrently: true
      )
    end
  end

  policies do
    # The platform-admin bypass, reachable only by an actor that names itself an
    # admin, is prepended by `Lagrange.Resource.OperatorAccess`.
    policy action_type(:read) do
      authorize_if(expr(tenant_id == ^context(:tenant_id)))
    end

    policy action_type(:create) do
      authorize_if(
        {Lagrange.Scope.Checks.OwnsParent,
         parent: Lagrange.Engine.Run, attribute: :run_id, two_sided?: false}
      )
    end

    # ⚠️ Open only because the action's first step is an authorized `Ash.get`
    # under the caller's opts: the `:read` policy above decides who sees the row.
    policy action(:tool_result) do
      authorize_if(always())
    end
  end

  # Isolated on its own `tenant_id`, so the transcript page needs no join to
  # the run.
  tenant_isolation do
    isolated?(true)
  end

  tenant_content do
    key(:tenant_id)
    from(:run)
    removed_with(:run)
  end

  attributes do
    attribute :tenant_id, :uuid do
      writable?(false)
      allow_nil?(false)
    end

    uuid_v7_primary_key(:id)

    # ⚠️ Not in any action's `accept` list. A caller-supplied `seq` would make
    # the ordering guarantee a matter of caller discipline, which is what
    # `EmitRunEvent` exists to take away from callers.
    attribute :seq, :integer do
      allow_nil?(false)
      public?(true)
      constraints(min: 1)
    end

    attribute :kind, :atom do
      allow_nil?(false)
      public?(true)
    end

    # Nullable: `:gate_opened` and `:terminal` belong to the run, not to any one
    # stage. Inventing a stage for them would make "which stage produced this"
    # answerable in cases where it has no answer.
    attribute(:stage_id, :uuid, public?: true)

    attribute :payload, :map do
      allow_nil?(false)
      public?(true)
      default(%{})
    end

    # Separate from `inserted_at`: when the thing happened, versus when the row
    # was written. They differ whenever an emission is retried.
    attribute :occurred_at, :utc_datetime_usec do
      allow_nil?(false)
      public?(true)
      default(&Lagrange.Engine.Clock.now/0)
    end

    create_timestamp(:inserted_at)
  end

  relationships do
    belongs_to :run, Run do
      allow_nil?(false)
      public?(true)
      attribute_writable?(true)
    end
  end

  actions do
    # ⚠️ Reads, `:emit` and `:compact`, and deliberately nothing else. `defaults`
    # is where `:update` and `:destroy` would arrive without anyone deciding to
    # add them.
    read :read do
      description("Every run event the caller's tenant can see.")
      primary?(true)
      pagination(keyset?: true, required?: false)
    end

    read :for_run do
      description("""
      One run's whole transcript, in `seq` order.
      """)

      argument :run_id, :uuid do
        allow_nil?(false)
      end

      filter(expr(run_id == ^arg(:run_id)))
      prepare(build(sort: [seq: :asc]))
    end

    # A viewer that joins mid-run reads history to date, then
    # subscribes. The `after` argument is what makes the second half of that
    # cheap -- and it is exclusive, so a subscriber passes the last `seq` it
    # actually saw rather than guessing at the next one.
    read :for_run_after do
      description("""
      A run's events after a `seq` the caller has already seen, exclusive, so a
      viewer joining mid-run reads history to date and then subscribes.
      Exclusive rather than inclusive so a subscriber passes the last `seq` it saw
      rather than guessing at the next one.
      """)

      argument :run_id, :uuid do
        allow_nil?(false)
      end

      argument :after_seq, :integer do
        allow_nil?(false)
        default(0)
      end

      filter(expr(run_id == ^arg(:run_id) and seq > ^arg(:after_seq)))
      prepare(build(sort: [seq: :asc]))
    end

    # Two `after_action` hooks re-read the event they just wrote to announce it,
    # and both ask here so they cannot disagree. A run can carry two terminal
    # events, so without a `sort` "the terminal event" is whichever row PostgreSQL
    # hands back first.
    #
    # ⚠️ The `sort` is the whole point of this action.
    read :latest_for_run_of_kind do
      description("""
      The newest event of one kind on one run, by `seq`. Exists so the two
      announcement hooks ask the same question the same way; the `sort` is what
      makes `limit(1)` deterministic on a run carrying more than one row of the
      kind asked for.
      """)

      argument :run_id, :uuid do
        allow_nil?(false)
      end

      # ⚠️ Constrained to `kinds/0`: an unconstrained atom would accept `:termnal`
      # and return nothing, which every caller reads as *no such event yet*.
      argument :kind, :atom do
        allow_nil?(false)
      end

      validate(Lagrange.Engine.RunEvent.Validations.DeclaredKind)
      filter(expr(run_id == ^arg(:run_id) and kind == ^arg(:kind)))
      prepare(build(sort: [seq: :desc], limit: 1))
    end

    # Narrower than the neighbour above: *did this particular stage hand off*
    # (`Lagrange.Engine.StageSettlement.handed_off?/1`). Answering it with the newest
    # event of the kind would compare the wrong `stage_id` once a successor handed
    # off, and advance the run a second time.
    #
    # ⚠️ `stage_id` is nullable on the attribute but required here: an unfiltered
    # `nil` would match every stage-less event of the kind.
    read :latest_for_stage_of_kind do
      description("""
      The newest event of one kind on one stage of one run, by `seq`. Exists so
      a stage's own guard is a single-row read instead of a scan of the run's
      whole transcript.
      """)

      argument :run_id, :uuid do
        allow_nil?(false)
      end

      argument :stage_id, :uuid do
        allow_nil?(false)
      end

      argument :kind, :atom do
        allow_nil?(false)
      end

      validate(Lagrange.Engine.RunEvent.Validations.DeclaredKind)

      filter(
        expr(run_id == ^arg(:run_id) and stage_id == ^arg(:stage_id) and kind == ^arg(:kind))
      )

      prepare(build(sort: [seq: :desc], limit: 1))
    end

    create :emit do
      description("""
      Appends one event to a run's transcript and, unless `fan_out?` is false,
      announces it. `seq` is allocated under a row lock held to the end of this
      transaction, which is why the action stays transactional. The one caller that
      suppresses the fan-out writes a terminal event inside the transition's own
      transaction, where announcing early would put a terminal signal on the bus
      before the run's row had committed.
      """)

      accept([:run_id, :kind, :stage_id, :payload, :occurred_at])

      # Persistence and announcement are separable; every ordinary caller wants
      # both, so the default is `true`.
      #
      # `Lagrange.Engine.Changes.EmitTerminalEvent` is the exception: it writes inside
      # the transition's transaction, and a fan-out from there would announce a row
      # not yet committed, or a phantom if the outer transaction rolled back.
      argument :fan_out?, :boolean do
        allow_nil?(false)
        default(true)
      end

      # ⚠️ Explicit, though it is the default: `EmitRunEvent` allocates `seq` under a
      # row lock held to the end of this transaction. With `transaction? false` it
      # still inserts, and races silently once two processes emit at once.
      transaction?(true)

      # ⚠️ On the action, not in a caller: every emitter reaches the row through
      # here, so a failed call stays distinguishable in what is stored.
      #
      # A settle that forgot its call's name borrows the invoke's rather than being
      # refused; declared first, so the validation below reads the repair.
      change({Lagrange.Engine.Changes.ReplaceNul, attributes: [:payload]})
      change(Lagrange.Engine.Changes.NameASettledCall)

      validate(Lagrange.Engine.RunEvent.Validations.DeclaredKind)
      validate(Lagrange.Engine.RunEvent.Validations.TranscriptPayload)

      # ⚠️ Asks whether the run may still have events at all: an invocation can
      # outlive its run's terminal event and keep writing transcript rows.
      validate(Lagrange.Engine.RunEvent.Validations.RunIsLive)

      # On the action so every emitter of a flow run names its step (`engine/FR-563`).
      change(Lagrange.Engine.RunEvent.Changes.FlowWords)

      change(Lagrange.Engine.Changes.EmitRunEvent)
    end

    update :compact do
      description("""
      Cuts the file bodies `Lagrange.Engine.RunEvent.Compaction` names from a
      finished run's event, once `Lagrange.Engine.RunArchive` has archived them.
      """)

      accept([])
      require_atomic?(false)
      change(Lagrange.Engine.RunEvent.Changes.Compact)
    end

    action :tool_result, :term do
      description("A settled tool call's whole result, inline or offloaded.")
      argument(:event_id, :uuid, allow_nil?: false)
      run(Lagrange.Engine.RunEvent.ToolResult)
    end
  end

  identities do
    # ⚠️ No `pre_check_with`: it adds an eager-validation hook to every action and
    # breaks atomic updates. The database enforces this; a check-then-act races.
    identity(:one_seq_per_run, [:run_id, :seq])
  end
end
