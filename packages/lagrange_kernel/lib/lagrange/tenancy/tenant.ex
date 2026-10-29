defmodule Lagrange.Tenancy.Tenant do
  @moduledoc """
  A tenant, the isolated party. A tenant is a row and only a row.

  This resource defines tenants, so it is not itself tenant-scoped. Platform
  data is isolated by attribute and policy; tenant application data lives in a
  logical database per sandbox, so provisioning
  issues no DDL.

  `state` is never directly writable: every transition goes through a named
  action, which makes the lifecycle enforceable.
  """
  use Ash.Resource,
    otp_app: :lagrange_platform,
    domain: Lagrange.Tenancy,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    extensions: [AshStateMachine, Lagrange.Resource.OperatorAccess, Lagrange.Resource],
    authorizers: [Ash.Policy.Authorizer]

  alias Lagrange.Tenancy.Changes.BroadcastStateChange
  alias Lagrange.Tenancy.Changes.EmitLifecycleTelemetry
  alias Lagrange.Tenancy.Changes.SetStateChangedAt

  postgres do
    table("tenants")

    # The founding bound counts this column on every creation request; without
    # the index that is a sequential scan over every tenant.
    custom_indexes do
      index([:created_by_id], name: "tenants_created_by_id_index")
    end

    identity_wheres_to_sql(unique_house: ~s("house?"))
  end

  state_machine do
    initial_states([:provisioning])
    default_initial_state(:provisioning)

    transitions do
      transition(:activate, from: :provisioning, to: :active)
      transition(:suspend, from: :active, to: :suspended)
      transition(:resume, from: :suspended, to: :active)
      transition(:offboard, from: [:active, :suspended], to: :offboarding)
    end
  end

  # An operator's plan decision, suspension or offboarding needs a fresh second
  # factor. Resuming restores service and harms no one.
  operator_access do
    sensitive_actions([:override_plan, :clear_plan_override, :suspend, :offboard])
  end

  tenant_isolation do
    isolated?(:by_check)

    reason(
      "the row is the tenant: a read compares " <>
        "id with ^context(:tenant_id), a comparison on the row's own " <>
        "id"
    )
  end

  policies do
    # `Lagrange.Resource.OperatorAccess` prepends the platform-admin bypass here.
    # A member may rename their own organization (`studio/FR-026`).
    bypass action(:rename) do
      authorize_if(expr(exists(memberships, user_id == ^actor(:id))))
    end

    # Every lifecycle transition is admin-only; there is no non-admin path.
    policy action_type([:create, :update, :destroy]) do
      authorize_if(actor_attribute_equals(:platform_admin?, true))
    end

    # A tenant scope may read only its own row.
    policy action_type(:read) do
      authorize_if(expr(id == ^context(:tenant_id)))
    end
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :name, :string do
      allow_nil?(false)
      public?(true)

      # A data-layer backstop only; the rule is
      # `Lagrange.Tenancy.Validations.NameIsWellFormed`.
      constraints(min_length: 1, max_length: Lagrange.Tenancy.TenantName.max_length())
    end

    # The account that founded this organization, counted by the founding
    # bound. `nil` for an operator provision or an older row. A bare `:uuid`,
    # not a `belongs_to`, so no cascade from a deleted account reaches it.
    attribute :created_by_id, :uuid do
      allow_nil?(true)
      public?(true)
      # Immutable: it records an act, and the act does not happen twice.
      writable?(false)
    end

    # Written only by state-machine transitions; `public? false` keeps it out of
    # any `accept` list, so no action can set it directly.
    attribute :state, :atom do
      allow_nil?(false)
      default(:provisioning)
      constraints(one_of: [:provisioning, :active, :suspended, :offboarding])
      public?(false)
      writable?(false)
    end

    attribute :state_changed_at, :utc_datetime_usec do
      allow_nil?(true)
      public?(true)
      writable?(false)
    end

    # Recorded evidence that something is provisioning this row. Written and
    # cleared by `Lagrange.Tenancy.Changes.HoldProvisionClaim`; read only by
    # `Lagrange.Tenancy.Stranded`.
    attribute :provision_claim_expires_at, :utc_datetime_usec do
      allow_nil?(true)
      public?(false)
      writable?(false)
    end

    # The account's commercial standing, one of `Lagrange.Tenancy.Plans.keys/0`;
    # Its readers ask only `Plans.paid?/1`.
    # Defaults to `:free`, the cheapest value to be wrong about. Not writable:
    # it is set only through the plan actions.
    attribute :plan, :atom do
      allow_nil?(false)
      default(:free)
      public?(true)
      writable?(false)
      constraints(one_of: Lagrange.Tenancy.Plans.keys())
    end

    # An operator's decision about the plan, which wins over
    # the subscription until it is cleared. Written only by `:override_plan`
    # and `:clear_plan_override`.
    attribute :plan_override, :atom do
      allow_nil?(true)
      public?(true)
      writable?(false)
      constraints(one_of: Lagrange.Tenancy.Plans.keys())
    end

    attribute :plan_override_reason, :string do
      allow_nil?(true)
      public?(true)
      writable?(false)
    end

    attribute :suspended_reason, :string do
      allow_nil?(true)
      public?(true)
      writable?(false)
    end

    # Default for a new run's raw-capture switch. Per tenant, not app config:
    # the capture holds prompts and tool I/O verbatim.
    attribute :capture_raw_stream_by_default?, :boolean do
      allow_nil?(false)
      public?(true)
      default(false)
    end

    # The platform's own tenant, which operators work as. Set
    # only by `:provision_house`; the partial unique index on `:unique_house`
    # makes there be at most one.
    attribute :house?, :boolean do
      allow_nil?(false)
      default(false)
      public?(true)
      writable?(false)
    end

    create_timestamp(:inserted_at)
    update_timestamp(:updated_at)
  end

  # For the admin tenant list's member count and email search. Not public, and
  # adds no foreign key: it only names the join. The member resource is
  # configured, so Tenancy names no higher context (`platform/FR-012`).
  relationships do
    has_many :memberships,
             Application.compile_env(:lagrange_kernel, [__MODULE__, :member_resource]) ||
               Application.compile_env(
                 :lagrange_platform,
                 [__MODULE__, :member_resource],
                 Lagrange.Accounts.Membership
               ) do
      destination_attribute(:tenant_id)
      public?(false)
    end
  end

  actions do
    # Written out rather than `defaults([:read])` to carry a description; keep
    # the pagination block or it silently stops paginating.
    read :read do
      primary?(true)

      description("""
      The caller's own tenant row, and no other. This resource defines tenants,
      so the scope it is read under is the only row it may return.
      """)

      pagination(
        keyset?: true,
        offset?: true,
        countable: true,
        max_page_size: 250,
        required?: false
      )
    end

    read :active do
      description("Only tenants whose store is ready to serve (FR-005b).")
      filter(expr(state == :active))
    end

    create :provision do
      description("""
      Creates the tenant row. It issues no DDL (`tenancy/FR-001`).

      ⚠️ It runs inside a transaction: there are no tenant schemas
      (`openspec/adr/0003-two-planes-two-logical-databases.md`), so there is no
      second half to disagree with the row and no DDL that would need to run
      outside one.

      A row that is inserted and then abandoned before `activate` is still
      possible, because the caller may die between the two. That is safe by
      construction -- an un-`active` tenant yields no scope -- and
      `Lagrange.Tenancy.Workers.TenancyReconciler` sweeps it (017 `FR-052`).
      """)

      accept([:name])

      # `nil` for operator paths. Written in the `INSERT` that claims the name,
      # so `Lagrange.Accounts.OrganizationCreation` can tell its own half-finished
      # creation from someone else's organization.
      argument :created_by_id, :uuid do
        allow_nil?(true)
      end

      # The only action that inserts a tenant row, so the founding bound is
      # checked here. Declared before every change, so a refused row is never
      # inserted.
      validate(Lagrange.Tenancy.Validations.WithinFoundingBound)

      change(set_attribute(:created_by_id, arg(:created_by_id)))

      # Here, not in the resource `changes` block: only this action provisions.
      change(Lagrange.Tenancy.Changes.HoldProvisionClaim)

      change(SetStateChangedAt)
      change({EmitLifecycleTelemetry, event: :provisioned})
    end

    create :provision_house do
      description("""
      Returns the house tenant, provisioning and activating it named after the
      product (or "<product> house" when an organization holds that name) when there is
      none (`tenancy/FR-009`). Idempotent under concurrency: the
      insert is an upsert on the partial unique index, so a second caller gets
      the first caller's row.
      """)

      accept([])
      upsert?(true)
      upsert_identity(:unique_house)
      upsert_fields([:house?])

      change(Lagrange.Tenancy.Changes.LockHouse)
      change(Lagrange.Tenancy.Changes.HouseName)
      change(set_attribute(:house?, true))
      change(SetStateChangedAt)
      change(Lagrange.Tenancy.Changes.ActivateHouse)
    end

    update :rename do
      description("""
      Renames the organization from its settings (`accounts/FR-016`,
      `studio/FR-026`). Any member may; the name follows `Lagrange.Tenancy.TenantName`
      and stays unique per founder.
      """)

      accept([:name])
      require_atomic?(false)
    end

    update :activate do
      description("Marks the store ready to serve. Only from `provisioning` (FR-023d).")
      accept([])
      require_atomic?(false)

      change(transition_state(:active))
      change(SetStateChangedAt)
      change({EmitLifecycleTelemetry, event: :activated})
      change(BroadcastStateChange)
    end

    update :suspend do
      description("""
      Stops the tenant being served. Broadcasts so open connections and queued
      work learn about it, not only subsequent requests (FR-005b).
      """)

      # The platform cannot turn its own tenant off.
      validate(Lagrange.Tenancy.Validations.NotHouse)

      accept([])
      require_atomic?(false)

      argument :reason, :string do
        allow_nil?(false)
        constraints(min_length: 1)
      end

      change(transition_state(:suspended))
      change(set_attribute(:suspended_reason, arg(:reason)))
      change(SetStateChangedAt)
      change({EmitLifecycleTelemetry, event: :suspended})
      change(BroadcastStateChange)
    end

    update :resume do
      description("""
      Returns a suspended tenant to service. An operator gives a reason, which
      the audit records; the system actor needs none (`tenancy/FR-011`).
      """)

      # The house tenant is never suspended, so there is nothing to resume.
      validate(Lagrange.Tenancy.Validations.NotHouse)

      accept([])
      require_atomic?(false)

      argument :reason, :string do
        allow_nil?(true)
      end

      validate(Lagrange.Tenancy.Validations.OperatorReason)

      change(transition_state(:active))
      change(set_attribute(:suspended_reason, nil))
      change(SetStateChangedAt)
      change({EmitLifecycleTelemetry, event: :resumed})
      change(BroadcastStateChange)
      change(Lagrange.Tenancy.Changes.QueueResumedJobs)
    end

    update :set_plan do
      description("""
      Moves the account onto a plan, and re-derives the availability of every
      environment it owns in the same transaction.

      A plan change that left the account's environments running on the old
      terms would have changed nothing that matters, so the fan-out is part of
      the action rather than a follow-up somebody remembers. It stops no
      sandbox: a downgraded account's production sandbox becomes on-demand and
      is then stopped by the ordinary idle sweep, when it is idle, on the
      ordinary terms.
      """)

      # Admin-only through the resource's update policy. The platform cannot
      # turn its own tenant off.
      validate(Lagrange.Tenancy.Validations.NotHouse)

      accept([])

      # The fan-out below reads and writes another resource, which no atomic
      # expression over this row can express.
      require_atomic?(false)

      argument :plan, :atom do
        allow_nil?(false)
        constraints(one_of: Lagrange.Tenancy.Plans.keys())
      end

      change(set_attribute(:plan, arg(:plan)))
      change({Lagrange.Tenancy.Changes.RunLifecycle, step: :plan_changed})
    end

    update :derive_plan do
      description("""
      Sets the plan from the override, else the live subscription, else free
      (`tenancy/FR-010`, `billing/FR-006`), and re-derives every environment
      the account owns, as `:set_plan` does. Called by the subscription
      actions in their own transaction.
      """)

      accept([])
      require_atomic?(false)

      change(Lagrange.Tenancy.Changes.DerivePlan)
      change({Lagrange.Tenancy.Changes.RunLifecycle, step: :plan_changed})
    end

    update :override_plan do
      description("""
      An operator fixes the plan regardless of the subscription, with a reason
      shown wherever the plan is (`tenancy/FR-010/S1`).
      """)

      validate(Lagrange.Tenancy.Validations.NotHouse)
      accept([])
      require_atomic?(false)

      argument :plan, :atom do
        allow_nil?(false)
        constraints(one_of: Lagrange.Tenancy.Plans.keys())
      end

      argument :reason, :string do
        allow_nil?(false)
        constraints(min_length: 1)
      end

      change(set_attribute(:plan_override, arg(:plan)))
      change(set_attribute(:plan_override_reason, arg(:reason)))
      change(Lagrange.Tenancy.Changes.DerivePlan)
      change({Lagrange.Tenancy.Changes.RunLifecycle, step: :plan_changed})
    end

    update :clear_plan_override do
      description("""
      Removes the operator's override; the plan follows the subscription
      again, or is free without one (`tenancy/FR-010/S2`).
      """)

      validate(Lagrange.Tenancy.Validations.NotHouse)
      accept([])
      require_atomic?(false)

      argument :reason, :string do
        allow_nil?(true)
      end

      change(set_attribute(:plan_override, nil))
      change(set_attribute(:plan_override_reason, nil))
      change(Lagrange.Tenancy.Changes.DerivePlan)
      change({Lagrange.Tenancy.Changes.RunLifecycle, step: :plan_changed})
    end

    update :offboard do
      description("""
      Begins teardown. The store still exists until `finalize_offboarding`. An
      operator gives a reason and types the tenant's name; the system actor
      needs neither (`admin-console/FR-008`).
      """)

      # The platform cannot turn its own tenant off.
      validate(Lagrange.Tenancy.Validations.NotHouse)

      accept([])
      require_atomic?(false)

      argument :reason, :string do
        allow_nil?(true)
      end

      argument :confirm_name, :string do
        allow_nil?(true)
      end

      validate(Lagrange.Tenancy.Validations.OperatorReason)
      validate(Lagrange.Tenancy.Validations.ConfirmsName)

      change({Lagrange.Resource.Changes.RequireState, state: [:active, :suspended]})
      change(transition_state(:offboarding))
      change(SetStateChangedAt)
      change({EmitLifecycleTelemetry, event: :offboarding})
      change(BroadcastStateChange)
      change({Lagrange.Tenancy.Changes.RunLifecycle, step: :offboarding})
    end

    destroy :finalize_offboarding do
      description("""
      Queues the organization's export (`tenancy/FR-032`), runs the
      lifecycle's `offboarded` step (each participant may refuse, and a
      refusal changes nothing), queues the purge of the tenant's
      content (`tenancy/FR-015`), and then destroys the row.

      ⚠️ **There is no per-tenant schema to drop** (`tenancy/FR-001`,
      `openspec/adr/0003-two-planes-two-logical-databases.md`). Content goes
      through `Lagrange.Tenancy.Workers.PurgeTenant` after commit. Metering,
      identity and authorization evidence outlives the tenant that generated
      it, which is what the three resource `placement_test.exs` files assert.
      """)

      require_atomic?(false)

      change(Lagrange.Tenancy.Changes.ExportBeforePurge)
      change({Lagrange.Tenancy.Changes.RunLifecycle, step: :offboarded})

      change(Lagrange.Tenancy.Changes.QueuePurge)
    end

    destroy :discard_stranded do
      description("""
      Removes a `provisioning` row whose provisioning never finished (017
      `FR-052`, `FR-055`).

      ⚠️ **This is not offboarding and must never become a shortcut to it.**
      `:finalize_offboarding` withdraws memberships and de-identifies metering
      records, because it removes an organization people were working in. This
      one removes a row nobody ever reached: no members, nothing served, and
      nothing to de-identify.

      What it exists for is `FR-052`'s first half. A provision that dies after
      its insert leaves a row that holds its name against everybody -- including
      the account that just tried to use it, which is told the name is taken by
      an organization that does not work and that nobody owns. Removing the row
      is what makes the name available again.

      The guard is `Lagrange.Tenancy.Validations.IsStranded`, on the action rather
      than in this paragraph. `FR-055` is that requirement, and this action's
      first version is the reason it was written.
      """)

      require_atomic?(false)

      # First, so nothing runs against a row that is not wreckage.
      validate(Lagrange.Tenancy.Validations.IsStranded)

      change({EmitLifecycleTelemetry, event: :discarded})
    end
  end

  identities do
    identity(:unique_name, [:created_by_id, :name])
    identity(:unique_house, [:house?], where: expr(house? == true))
  end

  changes do
    # Stores the trimmed name the rule accepted, so names stay unique as seen.
    change(Lagrange.Tenancy.Changes.NormalizeName, on: [:create, :update])
  end

  validations do
    # On the resource, not one action: a property of the name,
    # scoped to the name being written so older stored names stay suspendable.
    validate(Lagrange.Tenancy.Validations.NameIsWellFormed, on: [:create, :update])
  end

  aggregates do
    count :member_count, :memberships do
      public?(true)
    end

    list(:member_emails, [:memberships, :user], :email)
  end

  calculations do
    # What the admin list's search box matches: the name and every member's
    # email, in one expression, so ash_backpex's `contains` search over a
    # searchable field finds a tenant by either in one query.
    calculate :search_text,
              :ci_string,
              expr(name <> " " <> fragment("array_to_string(?, ' ')", member_emails)) do
      public?(true)
    end

    # Platform-funded tokens in each tenant's current period.
    calculate :period_platform_tokens,
              :integer,
              Application.compile_env(:lagrange_kernel, [__MODULE__, :period_platform_tokens]) ||
                Application.compile_env(
                  :lagrange_platform,
                  [__MODULE__, :period_platform_tokens],
                  Lagrange.Metering.Calculations.PeriodPlatformTokens
                ) do
      public?(true)
    end
  end

  # Every resource uses `strategy :attribute`, so the tenant value is its id.
  defimpl Ash.ToTenant do
    def to_tenant(%{id: id}, _resource), do: id
  end
end
