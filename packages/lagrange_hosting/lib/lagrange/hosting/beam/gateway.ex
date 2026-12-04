defmodule Lagrange.Hosting.Beam.Gateway do
  @moduledoc """
  A host instance that runs tenant sandboxes and no platform code
  (FR-012, `SC-010`).

  `mark_available` refuses a gateway whose kernel cannot enforce cgroups, privilege
  separation and namespaces (`FR-007` – `FR-011`): such a host runs sandboxes but
  cannot confine them.

  Public schema, platform-only and never tenant-readable: placement surveys every
  gateway across all tenants.

  ## Memory is the placement currency

  `memory_reserved_mb` sums what each placed sandbox's environment has been
  measured to use, between a floor and the sandbox's cap (`sandbox/FR-288`).
  A sandbox that outgrows its reservation is re-reserved by `grow`, never
  stopped; the cap stays the limit the kernel enforces.
  """
  @moduledoc tier: :public
  use Ash.Resource,
    domain: Lagrange.Hosting,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [AshStateMachine, Lagrange.Resource.OperatorAccess, Lagrange.Resource]

  require Ash.Sort

  postgres do
    table("hosting_beam_gateways")
  end

  policies do
    bypass action([:readmit, :set_production_eviction]) do
      authorize_if(Lagrange.Operators.Checks.ActorIsOperator)
    end

    policy always() do
      forbid_if(always())
    end
  end

  # ⚠️ `state_attribute :status`: the default `:state` would give this resource two
  # lifecycle columns.
  state_machine do
    initial_states([:joining])
    default_initial_state(:joining)
    state_attribute(:status)

    transitions do
      transition(:mark_available, from: [:joining, :unavailable], to: :available)
      transition(:mark_unavailable, from: :*, to: :unavailable)
      transition(:drain, from: :available, to: :draining)
      transition(:readmit, from: :draining, to: :available)
    end
  end

  tenant_isolation do
    isolated?(false)

    reason(
      "platform-only sandbox bookkeeping: no tenant column, no owner_ref " <>
        "scoping, and every action forbidden to every tenant actor -- reached " <>
        "only by the platform actor and operators through OperatorAccess"
    )
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :node_name, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute :launch_target, :string do
      description(
        "The SSH destination sandboxes launch through; `nil` is the platform's own host."
      )

      allow_nil?(true)
      public?(true)
    end

    attribute :status, :atom do
      allow_nil?(false)
      public?(true)
      default(:joining)
      constraints(one_of: [:joining, :available, :draining, :unavailable])
    end

    attribute :max_sandboxes, :integer do
      allow_nil?(false)
      public?(true)
    end

    attribute :memory_total_mb, :integer do
      allow_nil?(false)
      public?(true)
    end

    attribute :memory_reserved_mb, :integer do
      allow_nil?(false)
      public?(true)
      default(0)
    end

    attribute :hardening_available, :boolean do
      allow_nil?(false)
      public?(true)
    end

    attribute :unavailable_reason, :atom do
      public?(true)
      constraints(one_of: [:hardening_absent, :heartbeat_lost, :probe_failed, :crashed, :manual])
    end

    # ⚠️ No heartbeat column: it goes stale the moment a node stops writing.
    # Node liveness comes from `:net_kernel.monitor_nodes/1` instead.
    attribute(:joined_at, :utc_datetime_usec, public?: true)
    attribute(:drained_at, :utc_datetime_usec, public?: true)

    # Whether a start short of memory may stop idle production sandboxes here
    # (`sandbox/FR-329`); `nil` takes `:evict_production_under_pressure`.
    attribute(:evict_production, :boolean, public?: true)

    create_timestamp(:inserted_at)
    update_timestamp(:updated_at)
  end

  actions do
    # ⚠️ Written out to carry a description: without its pagination block it stops paginating.
    read :read do
      primary?(true)

      description("""
      Every gateway host. Platform-only: the policies forbid this to every
      actor, because gateway topology names the mechanism that served a
      sandbox.
      """)

      pagination(
        keyset?: true,
        offset?: true,
        countable: true,
        max_page_size: 250,
        required?: false
      )
    end

    # ⚠️ Written out for the same reason as `:read` above. Both flags below are
    # what the `defaults` expansion sets and a hand-written destroy does not:
    # Ash 3 defaults `require_atomic?` and `atomic_upgrade?` to `true`.
    destroy :destroy do
      primary?(true)
      description("Removes a gateway host from the fleet.")
      require_atomic?(false)
      atomic_upgrade?(false)
    end

    create :register do
      description(
        "Discovered via cluster membership (research R7). Enters `joining`, never `available`."
      )

      accept([:node_name, :launch_target, :max_sandboxes, :memory_total_mb, :hardening_available])

      validate(Lagrange.Hosting.Beam.Gateway.Validations.NotPlatformInstance)

      change(set_attribute(:status, :joining))
    end

    update :record_conformance do
      description("Records whether the gateway's conformance run passed (`sandbox/FR-280`).")
      accept([:hardening_available])
    end

    update :mark_available do
      description("Admits the gateway. Rejected when hardening is absent (R9).")
      require_atomic?(false)
      accept([])

      validate attribute_equals(:hardening_available, true) do
        message("cannot admit a gateway that cannot enforce confinement (005 R9)")
      end

      change(transition_state(:available))
      change(set_attribute(:joined_at, &DateTime.utc_now/0))
      change(set_attribute(:unavailable_reason, nil))
    end

    # ⚠️ `from: [:joining, :unavailable]`, not `:*`: `:joining` is first
    # admission, `:unavailable` is recovery. Only an operator's `:readmit`
    # ends a drain.

    update :mark_unavailable do
      description("Heartbeat lost, probe failed, or crashed. Reachable from any state.")
      require_atomic?(false)

      argument :reason, :atom do
        allow_nil?(false)
        default(:heartbeat_lost)

        constraints(
          one_of: [:hardening_absent, :heartbeat_lost, :probe_failed, :crashed, :manual]
        )
      end

      accept([])

      change(transition_state(:unavailable))
      change(set_attribute(:unavailable_reason, arg(:reason)))
      change(Lagrange.Hosting.Beam.Gateway.Changes.ReleaseOnLoss)
    end

    update :drain do
      description("Stops new placements; existing sandboxes run to completion.")
      require_atomic?(false)
      accept([])

      change(transition_state(:draining))
      change(set_attribute(:drained_at, &DateTime.utc_now/0))
    end

    update :readmit do
      description("An operator ends a drain; waiting starts are placed again (`sandbox/FR-292`).")
      require_atomic?(false)
      accept([])

      change(transition_state(:available))
      change(set_attribute(:unavailable_reason, nil))

      change(
        after_action(fn _changeset, gateway, _context ->
          :ok = Lagrange.Hosting.Beam.Links.open(gateway)
          :ok = Lagrange.Hosting.Workers.AwaitCapacity.wake()
          {:ok, gateway}
        end)
      )
    end

    update :set_production_eviction do
      description(
        "An operator turns production eviction on or off; `nil` restores the default (`sandbox/FR-329`)."
      )

      accept([:evict_production])
    end

    read :with_capacity_for do
      description("Gateways that can host a sandbox needing `memory_mb` (FR-013, R9).")

      argument :memory_mb, :integer do
        allow_nil?(false)
      end

      # ⚠️ `hardening_available` is checked here too: a gateway marked unavailable and back
      # keeps its `status` without the flag being rechecked.
      filter(
        expr(
          hardening_available == true and
            status == :available and
            memory_reserved_mb + ^arg(:memory_mb) <= memory_total_mb
        )
      )

      prepare(
        build(sort: [{Ash.Sort.expr_sort(memory_total_mb - memory_reserved_mb, :integer), :desc}])
      )
    end

    update :reserve_memory do
      description("Reserves a sandbox's cap against this gateway's capacity.")
      require_atomic?(false)

      argument(:memory_mb, :integer, allow_nil?: false)

      accept([])

      change(Lagrange.Hosting.Beam.Gateway.Changes.ReserveMemory)
    end

    update :grow do
      description(
        "Adds a sandbox's refit, up or down, to this gateway's reservation without the capacity check (`sandbox/FR-288`)."
      )

      argument(:memory_mb, :integer, allow_nil?: false)

      accept([])

      change(atomic_update(:memory_reserved_mb, expr(memory_reserved_mb + ^arg(:memory_mb))))
    end

    update :recount do
      description(
        "Sets the reserved memory to the sum of the gateway's active placements (`sandbox/FR-309`)."
      )

      accept([:memory_reserved_mb])
    end

    update :release_memory do
      description(
        "Returns a released sandbox's cap to this gateway's capacity, never below zero."
      )

      argument(:memory_mb, :integer, allow_nil?: false)

      accept([])

      change(
        atomic_update(
          :memory_reserved_mb,
          expr(
            if memory_reserved_mb > ^arg(:memory_mb) do
              memory_reserved_mb - ^arg(:memory_mb)
            else
              0
            end
          )
        )
      )
    end
  end

  identities do
    identity(:unique_node_name, [:node_name])
  end
end
