defmodule Lagrange.Engine.RunDirective do
  @moduledoc """
  A person's sentence addressed to a role of a run in flight.

  ## Why a row

  A sentence in a socket assign is gone on remount, and a message accepted then
  lost to a reload was never accepted, so it is persisted first.

  Not a `RunEvent` kind: delivery changes after the row is written, and
  `Lagrange.Engine.RunEvent` is append-only.

  ## Two nullable stamps, not one status column

  `delivered_at` is nil until a role's input carried the sentence;
  `undelivered_at` is nil until the run ended with it pending;
  `withdrawn_at` is nil until a progress answer took it back
  (`studio/FR-287`). All absent is *pending*.

  ⚠️ **Nothing here delivers into an invocation in flight**: the harness gets
  its prompt at `exec`; a sentence reaches the run at its next boundary.
  """
  use Ash.Resource,
    domain: Lagrange.Engine,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource, Lagrange.Resource.OperatorAccess]

  alias Lagrange.Engine.Run

  postgres do
    table("engine_run_directives")

    custom_indexes do
      index([:run_id, :id], name: "engine_run_directives_run_id_id_index", concurrently: true)

      # `:pending` is read at every boundary of every live run. Partial, because
      # delivered and abandoned sentences accumulate and are never what is asked.
      index([:run_id, :inserted_at],
        name: "engine_run_directives_pending",
        where: "delivered_at IS NULL AND undelivered_at IS NULL AND withdrawn_at IS NULL"
      )
    end
  end

  policies do
    # The platform-admin bypass -- the explicitly authorized admin path --
    # is prepended here by
    # `Lagrange.Resource.OperatorAccess`. See that module for why it cannot be a
    # fragment.
    policy action_type(:read) do
      authorize_if(expr(run.tenant_id == ^context(:tenant_id)))
    end

    policy action_type(:create) do
      authorize_if(
        {Lagrange.Scope.Checks.OwnsParent,
         parent: Lagrange.Engine.Run, attribute: :run_id, two_sided?: false}
      )
    end

    policy action_type([:update, :destroy]) do
      authorize_if(expr(run.tenant_id == ^context(:tenant_id)))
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

  attributes do
    attribute :tenant_id, :uuid do
      writable?(false)
      allow_nil?(false)
    end

    uuid_v7_primary_key(:id)

    # ⚠️ No literal list of roles here: `Lagrange.Engine.Role` is the vocabulary,
    # carrying the text a person sees and the order
    # `Lagrange.Engine.Pipeline.role_after/1` reads.
    attribute :role, Lagrange.Engine.Role do
      allow_nil?(false)
      public?(true)
    end

    # The person's words, as they typed them. Not summarised and not
    # normalised: what the role is handed has to be what was said.
    attribute :body, :string do
      allow_nil?(false)
      public?(true)
      constraints(min_length: 1, trim?: true)
    end

    # Nil until a role's input actually carried it.
    attribute(:delivered_at, :utc_datetime_usec, public?: true)

    # Nil until the run ended with the sentence still pending.
    attribute(:undelivered_at, :utc_datetime_usec, public?: true)

    attribute(:withdrawn_at, :utc_datetime_usec, public?: true)

    # The sentence this directive came from, or nil for an older row. A plain
    # column: nothing reads the message through here, and
    # `Lagrange.Engine.Changes.SettleMessage` settles it by id.
    attribute(:message_id, :uuid, public?: true)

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
    read :read do
      description("Every directive the caller's tenant can see.")
      primary?(true)
    end

    # ⚠️ Pending is two absences: filtering only on `delivered_at` would hand an
    # ended run's abandoned sentences back to the next boundary that asked.
    read :pending do
      description("""
      Everything still to be delivered for one run, oldest first. Pending means
      no stamp is set: not yet delivered, not yet abandoned by a run that
      ended, and not withdrawn by a progress answer. Oldest first because the sentences are a
      person's, in the order they said them.
      """)

      argument :run_id, :uuid do
        allow_nil?(false)
      end

      filter(
        expr(
          run_id == ^arg(:run_id) and is_nil(delivered_at) and
            is_nil(undelivered_at) and is_nil(withdrawn_at)
        )
      )

      prepare(build(sort: [inserted_at: :asc, id: :asc]))
    end

    # Everything said to one run, delivered or not -- what the surface renders.
    # The opposite of `:pending`, which is what a boundary still owes.
    read :for_run do
      description("""
      Every directive of one run, oldest first, whatever became of it. The
      order is the order the person said them in.
      """)

      argument :run_id, :uuid do
        allow_nil?(false)
      end

      filter(expr(run_id == ^arg(:run_id)))
      prepare(build(sort: [inserted_at: :asc, id: :asc]))
    end

    # Everything said in one conversation, across its runs: a sentence stays
    # the person's after the run it was sent to ended and the next one began.
    read :for_thread do
      description("""
      Every directive of every run of one thread, oldest first, whatever became
      of it. The order is the order the person said them in.
      """)

      argument :thread_id, :uuid do
        allow_nil?(false)
      end

      filter(expr(run.thread_id == ^arg(:thread_id)))
      prepare(build(sort: [inserted_at: :asc, id: :asc]))
    end

    create :address do
      description("""
      Records a person's sentence against a run, addressed to the role that
      will receive it, before anything is said about it. The
      row is the acceptance: a message that exists only in a socket assign was
      never accepted.
      """)

      accept([:run_id, :role, :body, :message_id])
    end

    update :mark_delivered do
      description("""
      Stamps the moment a role's input actually carried this sentence. Called
      inside the same transaction as the dispatch, so a dispatch that rolls
      back leaves the directive pending rather than claiming a delivery that
      never reached anyone.
      """)

      accept([])
      require_atomic?(false)
      change(set_attribute(:delivered_at, &Lagrange.Engine.Clock.now/0))
      change({Lagrange.Engine.Changes.SettleMessage, fate: :delivered})
    end

    update :mark_undelivered do
      description("""
      Stamps a sentence the run ended without ever delivering, so it is
      reported as undelivered rather than dropped. Not a
      delivery and not a failure of one -- the run stopped having boundaries.
      """)

      accept([])
      require_atomic?(false)
      change(set_attribute(:undelivered_at, &Lagrange.Engine.Clock.now/0))
      change({Lagrange.Engine.Changes.SettleMessage, fate: :undelivered})
    end

    update :withdraw do
      description("""
      Takes a still-pending sentence back from the run because the platform
      answered it in place (`studio/FR-287`), and settles its message
      `answered`. Refused once a boundary delivered it or the run abandoned
      it; `Lagrange.Engine.Directives.withdraw/2` holds the row lock that makes
      the check and the stamp one step against a boundary.
      """)

      accept([])
      require_atomic?(false)
      validate(absent([:delivered_at, :undelivered_at, :withdrawn_at]))
      change(set_attribute(:withdrawn_at, &Lagrange.Engine.Clock.now/0))
      change({Lagrange.Engine.Changes.SettleMessage, fate: :answered})
    end
  end

  validations do
    validate({Lagrange.Engine.Validations.DeclaredBy, fields: [role: :role]})
  end
end
