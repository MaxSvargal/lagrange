defmodule Lagrange.Hosting.Beam.Placement do
  @moduledoc """
  Which gateway hosts which sandbox.

  `cookie_ref` is a reference to the sandbox's distribution cookie, which lives in the
  secret store: a stored cookie would make a database read enough to join any
  sandbox's runtime.

  Released placements are kept as history; a partial unique index on `sandbox_id`
  where active permits one live placement per sandbox.

  `node_name` is the sandbox's node, `Gateway.node_name` the host's. ⚠️ It is
  normally `nil`: a sandbox boots as `:nonode@nohost`, and passing `name:` to `:peer`
  aborts its kernel with `nodistribution`.
  """
  @moduledoc tier: :public
  use Ash.Resource,
    domain: Lagrange.Hosting,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource.OperatorAccess, Lagrange.Resource]

  postgres do
    table("hosting_beam_placements")

    references do
      reference(:gateway, on_delete: :restrict)
    end

    custom_indexes do
      index([:gateway_id], name: "hosting_beam_placements_gateway_id_index")

      index([:sandbox_id],
        unique: true,
        where: "active",
        name: "hosting_beam_placements_one_active_per_sandbox"
      )
    end
  end

  policies do
    policy always() do
      forbid_if(always())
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

    attribute :sandbox_id, :string do
      allow_nil?(false)
      public?(true)
    end

    # ⚠️ `mechanism_ref` holds the sandbox id, not this: `list_running/0` returns ids, and a
    # mismatch makes reconciliation treat every live sandbox as an orphan.
    attribute :node_name, :string do
      allow_nil?(true)
      public?(true)
    end

    attribute :cookie_ref, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute(:os_pid, :integer, public?: true)

    attribute(:memory_mb, :integer, public?: true)

    attribute :active, :boolean do
      allow_nil?(false)
      public?(true)
      default(true)
    end

    attribute(:placed_at, :utc_datetime_usec, public?: true)
    attribute(:released_at, :utc_datetime_usec, public?: true)

    create_timestamp(:inserted_at)
    update_timestamp(:updated_at)
  end

  relationships do
    belongs_to :gateway, Lagrange.Hosting.Beam.Gateway do
      allow_nil?(false)
      public?(true)
    end
  end

  actions do
    # ⚠️ Written out to carry a description: without its pagination block it stops paginating.
    read :read do
      primary?(true)

      description("""
      Which gateway hosts which sandbox. Platform-only for the reason
      `Lagrange.Hosting.Beam.Gateway` gives, and more sharply: a placement names
      the sandbox's node and its cookie reference.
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
      description("Removes a placement, releasing the sandbox from its gateway.")
      require_atomic?(false)
      atomic_upgrade?(false)
    end

    create :place do
      description("""
      Binds one sandbox to the gateway hosting it, marking the row active as it
      is written. It takes a `cookie_ref` rather than the distribution cookie
      itself, so this table never holds what would be sufficient to join a
      sandbox's runtime. The partial unique index on an active `sandbox_id` is
      what refuses a second live placement.
      """)

      accept([:sandbox_id, :gateway_id, :node_name, :cookie_ref, :os_pid, :memory_mb])
      change(set_attribute(:placed_at, &DateTime.utc_now/0))
      change(set_attribute(:active, true))
    end

    update :release do
      description("Ends the placement, retaining the row as history.")
      accept([])

      change(set_attribute(:active, false))
      change(set_attribute(:released_at, &DateTime.utc_now/0))
    end

    update :renew do
      description(
        "Extends a placement's lease; a run-backed placement not renewed is released (`sandbox/FR-307`)."
      )

      accept([])
      change(set_attribute(:updated_at, &DateTime.utc_now/0))
    end

    update :resize do
      description("Records the memory a running sandbox now reserves (`sandbox/FR-288`).")
      accept([:memory_mb])
    end

    update :record_os_pid do
      description("""
      Records the operating-system process id of an already-placed sandbox,
      which is not known when the placement row is written. It reaches that one
      column and does not touch `active` or the release timestamps, so learning
      the pid can never revive a released placement.
      """)

      accept([:os_pid])
    end
  end
end
