defmodule Lagrange.Hosting.Beam.Gateway do
  @moduledoc """
  A host instance that runs tenant sandboxes and no platform code
  (FR-012, `SC-010`).

  ## `hardening_available` is an admission gate

  A gateway whose kernel cannot enforce cgroups, privilege separation, and
  namespaces cannot satisfy `FR-007` – `FR-011`. It can still run Elixir
  perfectly well — sandboxes launch, they serve requests, nothing looks wrong.
  What it cannot do is confine them, which makes a misconfigured host
  indistinguishable from a healthy one until an isolation test fails.

  So `mark_available` **rejects** when the flag is false, rather than warning.
  A warning is read after an incident; this has to prevent one
  (Principle II).

  ## Public schema, not tenant-scoped

  Placement surveys every gateway across all tenants to answer "where is there
  room", which a tenant-scoped table cannot do. The rows are platform
  infrastructure rather than tenant data — and per `data-model.md`
  §Authorization they are **never tenant-readable**, because `003` guarantees
  callers cannot determine which mechanism served them and gateway topology
  leaks exactly that.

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
    extensions: [AshStateMachine, Lagrange.Resource]

  require Ash.Sort

  postgres do
    table("hosting_beam_gateways")
  end

  policies do
    bypass action([:readmit, :set_production_eviction]) do
      authorize_if(Lagrange.Operators.Checks.ActorIsOperator)
    end

    # Platform-admin only, never tenant-readable (data-model.md §Authorization).
    # This is a contract requirement rather than caution: `003` guarantees a
    # caller cannot determine which mechanism served it, and gateway topology
    # names the mechanism outright.
    policy always() do
      forbid_if(always())
    end
  end

  # `state_attribute :status` -- the extension's default is `:state`, and
  # omitting the option here is the one way this resource ends up with two
  # lifecycle columns (contract S8); the migration this produces is empty.
  state_machine do
    initial_states([:joining])
    default_initial_state(:joining)
    state_attribute(:status)

    transitions do
      transition(:mark_available, from: [:joining, :unavailable], to: :available)
      # `mark_unavailable`'s own description: "Reachable from any state."
      transition(:mark_unavailable, from: :*, to: :unavailable)
      transition(:drain, from: :available, to: :draining)
      transition(:readmit, from: :draining, to: :available)
    end
  end

  # `Lagrange.Hosting` does not isolate on a
  # tenant. No resource in this domain carries a `tenant_id`; ownership is the
  # opaque `owner_ref` that the sandbox library defines and
  # `Lagrange.Hosting.Actor` supplies. This particular resource is not even owner-scoped -- it is
  # platform-only, `forbid_if(always())`, reached with `authorize?: false`.
  tenant_isolation do
    isolated?(false)

    reason(
      "platform-only sandbox bookkeeping: no tenant column, no owner_ref " <>
        "scoping, and every action forbidden to every actor -- reached only " <>
        "with authorize?: false"
    )
  end

  attributes do
    uuid_v7_primary_key(:id)

    # The Erlang node of the *host*, distinct from a sandbox's own node name.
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

    # The `ExSandbox.Hardening` capability probe's result, taken once at gateway
    # startup. Deliberately not naming an implementation: which one answers is
    # the gateway host's business, and a gateway that named one would have to
    # change to admit a host running another.
    attribute :hardening_available, :boolean do
      allow_nil?(false)
      public?(true)
    end

    # Why this gateway is unavailable, when it is. Recorded rather than
    # inferred: "hardening absent" and "heartbeat lost" need different
    # operator responses, and a bare status cannot distinguish them.
    attribute :unavailable_reason, :atom do
      public?(true)
      constraints(one_of: [:hardening_absent, :heartbeat_lost, :probe_failed, :crashed, :manual])
    end

    # ⚠️ No heartbeat column: it goes stale the moment a node stops writing.
    # Node liveness comes from `:net_kernel.monitor_nodes/1` instead.
    #
    # `:heartbeat_lost` in `unavailable_reason` above is an operator's word for
    # why a gateway was marked unavailable, not a reading this row takes.
    attribute(:joined_at, :utc_datetime_usec, public?: true)
    attribute(:drained_at, :utc_datetime_usec, public?: true)

    # Whether a start short of memory may stop idle production sandboxes here
    # (`sandbox/FR-329`); `nil` takes `:evict_production_under_pressure`.
    attribute(:evict_production, :boolean, public?: true)

    create_timestamp(:inserted_at)
    update_timestamp(:updated_at)
  end

  actions do
    # Written out rather than `defaults([:read])` only so it can carry a
    # description.
    #
    # ⚠️ The pagination block is what the default expansion sets: drop it and
    # this action silently stops paginating.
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

      # Platform isolation is a claim about every moment, not boot, so the check
      # lives here rather than in a startup script -- a gateway registered later
      # by a rejoining node would bypass one.
      validate(Lagrange.Hosting.Beam.Gateway.Validations.NotPlatformInstance)

      # Registration is discovery, not admission. A gateway arriving as
      # `available` would receive placements before anything had checked
      # whether it can confine them.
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

      # The admission gate. Expressed as a validation rather than a check in
      # calling code so that every path to `available` passes through it --
      # including one written later by someone who has not read this.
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

      # `validate attribute_equals(:status, :available)` -- the from-state
      # guard -- is deleted here: the `drain` transition below (`from:
      # :available`) is the same guard, declared rather than written out
      # (`contract.yaml`). Distinct from `mark_unavailable` on purpose: a
      # draining gateway's sandboxes are healthy and must not be marked
      # failed.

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

      # Every clause is load-bearing:
      #
      #   * `hardening_available` -- R9. A gateway that cannot confine must
      #     never receive tenant code, and `status` alone does not imply this:
      #     a gateway admitted while capable could have been marked unavailable
      #     and back without the flag being rechecked.
      #   * `status == :available` -- excludes `:draining` (running sandboxes
      #     finish, no new ones arrive) and `:joining` (not yet admitted).
      #   * the memory clause compares the requested reservation against what
      #     is already reserved, so a gateway whose reservations passed its
      #     total after a `grow` receives no further sandbox.
      filter(
        expr(
          hardening_available == true and
            status == :available and
            memory_reserved_mb + ^arg(:memory_mb) <= memory_total_mb
        )
      )

      # Most free memory first (design D4): spreading keeps one gateway's loss
      # from taking most of the fleet's sandboxes with it.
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
