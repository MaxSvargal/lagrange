defmodule Lagrange.Engine.TenantAdmission do
  @moduledoc """
  One row per tenant: how many runs it may execute at once, how many it is
  executing, and which of its threads was admitted last.

  ## A counter, not an aggregate and not ETS

  * An Ash **aggregate** over `Run` costs a subquery growing with the
    tenant's run history, before every run starts.
  * **ETS** is per node, so a per-node cap admits `cap × nodes` runs.

  ## `active_runs` counts runs that hold a slot

  A run's `holds_tenant_slot?` flag is the other half of this number. Admission
  reads the counter; `Lagrange.Engine.Workers.RunReconcileWorker` converges it with
  the flags, so a slot leaked by a crash does not shrink capacity for good.

  A run parked at a gate releases its slot (`Run.executing_states/0` is
  `[:running]`). `Lagrange.Engine.Admission` is the only module that writes here.

  ⚠️ A run **resuming** from a gate takes its slot back without the cap check
  (`Admission.occupy/2`), so a tenant can briefly exceed the cap.

  ## The cap is a column

  Raising one tenant's cap is a write, not a deployment. The default for a new
  row is compile-time (`default_cap/0`).
  """
  use Ash.Resource,
    domain: Lagrange.Engine,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource, Lagrange.Resource.OperatorAccess]

  alias Lagrange.Engine.Changes.ReleaseRunSlot
  alias Lagrange.Engine.Changes.ReserveRunSlot

  # ⚠️ `compile_env`, stated in `config/config.exs`: a runtime default invites a
  # cap that differs between nodes. Changing the platform default is a
  # deployment; changing a tenant's is `:set_cap`.
  @default_cap Application.compile_env(
                 :lagrange_engine,
                 [__MODULE__, :default_concurrent_run_cap],
                 5
               )

  @doc """
  The cap a tenant's admission row is opened with.

  Exported so a test can assert against the configured value rather than
  restating it.
  """
  @spec default_cap() :: pos_integer()
  def default_cap, do: @default_cap

  @doc "A tenant's concurrent run cap, its row opened if missing."
  @spec cap(Ash.UUID.t()) :: non_neg_integer()
  def cap(tenant_id), do: opened(tenant_id).concurrent_run_cap

  @doc "How many of a tenant's runs hold a slot now, its row opened if missing."
  @spec held(Ash.UUID.t()) :: non_neg_integer()
  def held(tenant_id), do: opened(tenant_id).active_runs

  defp opened(tenant_id) do
    {:ok, admission} = Lagrange.Engine.Admission.open(tenant_id, authorize?: false)
    admission
  end

  postgres do
    table("engine_tenant_admissions")

    custom_indexes do
      index([:tenant_id, :id],
        name: "engine_tenant_admissions_tenant_id_id_index",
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

    # ⚠️ On a create this compares the supplied `tenant_id` against the scope,
    # which `Lagrange.Engine.Checks` calls the weaker form. Here it is complete: this
    # row IS the tenant, with no parent whose persisted owner could be read.
    policy action(:open) do
      authorize_if(expr(tenant_id == ^context(:tenant_id)))
    end

    # The three counter movements. Scoped to the tenant rather than reserved to
    # the platform because `Lagrange.Engine.Admission` runs them under the caller's
    # own scope -- this domain's rule is that a path with a tenant available to
    # it does not pass `authorize?: false`.
    policy action([:reserve, :release_slot, :occupy]) do
      authorize_if(expr(tenant_id == ^context(:tenant_id)))
    end

    # The two that decide *how much* capacity there is, rather than using it.
    policy action([:set_cap, :reconcile, :converge]) do
      forbid_unless(actor_attribute_equals(:platform_admin?, true))
      authorize_if(always())
    end
  end

  # This resource's rows belong to one tenant,
  # and the read policy above is the enforcement. The declaration is checked --
  # `Lagrange.Resource.Verifiers.TenantIsolation` refuses to compile a resource
  # that claims this and has no policy a reader can grade as saying it.
  tenant_isolation do
    isolated?(true)
  end

  tenant_content do
    key(:tenant_id)
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :tenant_id, :uuid do
      allow_nil?(false)
      public?(true)
    end

    attribute :concurrent_run_cap, :integer do
      allow_nil?(false)
      public?(true)
      default(@default_cap)
      # Zero is a legitimate cap -- a tenant admitted to the platform but not
      # permitted to execute. It is not the same as having no row, which is a
      # tenant nothing has accounted for yet.
      constraints(min: 0)
    end

    attribute :active_runs, :integer do
      allow_nil?(false)
      public?(true)
      default(0)
      constraints(min: 0)
    end

    # The fairness cursor. Nullable: inventing a last thread for a tenant that has
    # admitted nothing would exclude a real thread from the first selection.
    attribute(:last_admitted_thread_id, :uuid, public?: true)

    create_timestamp(:inserted_at)
    update_timestamp(:updated_at)
  end

  actions do
    read :read do
      description("Every admission row the caller's tenant can see.")
      primary?(true)
    end

    read :for_tenant do
      description("""
      One tenant's admission accounting.
      """)

      argument :tenant_id, :uuid do
        allow_nil?(false)
      end

      filter(expr(tenant_id == ^arg(:tenant_id)))
    end

    # Opens a tenant's accounting, or returns the row it already has.
    #
    # ⚠️ Upsert rather than create: two racing admissions must not produce two
    # rows, and a check-then-act races even inside a transaction.
    #
    # ⚠️ `upsert_fields []` preserves what is there: overwriting would reset
    # `active_runs` to zero every time a tenant started a run.
    #
    # ⚠️ It accepts **only** `tenant_id`, so opening a row cannot set a cap and
    # the action can run under the tenant's own scope.
    create :open do
      description("""
      Opens a tenant's admission accounting, or returns the row it already has. An
      upsert that preserves what is there: two racing admissions must not produce
      two rows, and a create that overwrote would reset `active_runs` to zero every
      time a tenant started a run, which is the cap silently ceasing to exist. It
      accepts only `tenant_id`, so the cap comes from the column default and opening
      a row cannot set one.
      """)

      upsert?(true)
      upsert_identity(:unique_tenant)
      upsert_fields([])
      accept([:tenant_id])
    end

    # See `Lagrange.Engine.Changes.ReserveRunSlot`.
    #
    # ⚠️ `require_atomic? false`: `Ash.Actions.Update` discards a filter added
    # from a change's `atomic/3`, so an atomic reservation would run with no cap
    # check at all. The cap check sits in the `UPDATE`'s own `WHERE`.
    #
    # The increment itself is still an expression
    # (`Ash.Changeset.atomic_update/3`), so nothing is read and written back.
    update :reserve do
      description("""
      Takes a run slot when the tenant's cap allows and refuses when it does not.
      Deliberately not atomic: the cap check has to sit in the
      `UPDATE`'s own `WHERE`, and a filter added from an `atomic/3` callback is
      discarded, which is how a tenant capped at zero once admitted a run.
      """)

      require_atomic?(false)

      argument :thread_id, :uuid do
        allow_nil?(false)
      end

      change(ReserveRunSlot)
    end

    # See `Lagrange.Engine.Changes.ReleaseRunSlot` on why this
    # one cannot refuse.
    update :release_slot do
      description("""
      Gives a run slot back. Cannot refuse.
      """)

      require_atomic?(true)
      change(ReleaseRunSlot)
    end

    # A run resuming from a gate takes its slot back. **Not** `:reserve`: no cap
    # check, no cursor move. See the moduledoc.
    update :occupy do
      description("""
      Takes a slot back for a run resuming from a gate. Not `:reserve`: no cap check
      and no cursor move, because the run passed the cap when it was admitted.
      """)

      require_atomic?(true)
      change(atomic_update(:active_runs, expr(active_runs + 1)))
    end

    # Kept apart from the counter: one action accepting both a new ceiling and a
    # consumption would let a caller raise the limit in the write that uses it.
    update :set_cap do
      description("""
      Sets the tenant's concurrent-run cap. Kept apart from the counter so no caller
      can raise the ceiling in the same write that consumes against it.
      """)

      accept([:concurrent_run_cap])
    end

    # The reconciler's write. Separate from everything above because it is the
    # only action that **sets** the counter rather than moving it, and the
    # policy below is what keeps that out of a tenant's reach: a tenant able to
    # call this could zero its own usage and run without limit.
    update :reconcile do
      description("""
      Sets the counter to a measured value. The only action that sets it rather than
      moving it, which is why the policy keeps it out of a tenant's reach: a tenant
      able to call this could zero its own usage and run without limit.
      """)

      argument :active_runs, :integer do
        allow_nil?(false)
        constraints(min: 0)
      end

      change(atomic_update(:active_runs, expr(^arg(:active_runs))))
    end

    # The reconciler's pass, in one statement: each counter set to its
    # tenant's slot holders, counted inside the `UPDATE`. A count read first
    # would race the runs starting and ending in between.
    update :converge do
      description("""
      Sets the counter to the number of the tenant's runs holding a slot, counted in
      the same statement. Like `:reconcile`, it sets the counter rather than moving
      it, so it is kept out of a tenant's reach.
      """)

      change(
        atomic_update(
          :active_runs,
          expr(
            count(Lagrange.Engine.Run,
              filter: expr(tenant_id == parent(tenant_id) and holds_tenant_slot? == true)
            )
          )
        )
      )
    end
  end

  # ⚠️ No `pre_check_with`: its hook makes every atomic update, `:reserve`
  # included, raise `MustBeAtomic`. The unique index enforces one row.
  identities do
    identity(:unique_tenant, [:tenant_id])
  end
end
