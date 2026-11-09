defmodule Lagrange.Hosting.Beam.Placement do
  @moduledoc """
  Which gateway hosts which sandbox.

  ## `cookie_ref`, never the cookie

  Per-sandbox distribution cookies enforce isolation: a sandbox's node can only
  be joined by something holding its cookie. Storing the cookie in a queryable
  table would make **a database read sufficient to join any sandbox's
  runtime**, turning a read-only compromise into code execution in every tenant.
  So this column holds a reference; the cookie lives in the secret store,
  encrypted at rest.

  ## History is retained

  Released placements are kept rather than deleted, so operations stay
  attributable after a sandbox is gone or a gateway is decommissioned. The
  partial unique index on `sandbox_id where active` permits exactly one live
  placement while leaving that history intact — cross-gateway migration is out
  of scope, so a sandbox has one active placement for its lifetime.

  ## Two node names, and why this one is usually `nil`

  `node_name` here is the **sandbox's** node; `Gateway.node_name` is the
  **host's**.

  ⚠️ A sandbox does not run distributed, so this is normally `nil`. Sandboxes
  boot as `:nonode@nohost` and are reached over `:peer`'s stdio channel.

  Passing `name:` to `:peer` makes the sandbox kernel abort with
  `nodistribution`: `net_kernel` cannot start without a network, and
  `--unshare-net` leaves it no interfaces. The launch fails *because* the
  isolation works.

  The column stays, nullable, for a mechanism variant that runs sandboxes
  distributed on a private network, and so released placements keep whatever
  name they did have.

  This is a stronger isolation than the cookie alone: a node that
  never starts distribution cannot connect to anything whatever cookie it holds.
  """
  @moduledoc tier: :public
  use Ash.Resource,
    domain: Lagrange.Hosting,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource]

  postgres do
    table("hosting_beam_placements")

    references do
      reference(:gateway, on_delete: :restrict)
    end

    custom_indexes do
      index([:gateway_id], name: "hosting_beam_placements_gateway_id_index")

      # One live placement per sandbox, while retaining released rows as
      # history (data-model.md §Identity). A plain unique index on `sandbox_id`
      # would forbid the history; none at all would permit two active
      # placements, which means two runtimes for one sandbox.
      index([:sandbox_id],
        unique: true,
        where: "active",
        name: "hosting_beam_placements_one_active_per_sandbox"
      )
    end
  end

  policies do
    # Never tenant-readable, for the same reason as `Gateway` -- and more
    # sharply here, because a placement names the sandbox's node and its
    # cookie reference.
    policy always() do
      forbid_if(always())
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

    # `003`'s SandboxRecord uses a host-supplied string id, so this matches
    # that type rather than imposing a UUID.
    attribute :sandbox_id, :string do
      allow_nil?(false)
      public?(true)
    end

    # The sandbox's own Erlang node, when it has one. `nil` for the ordinary
    # undistributed case -- see the moduledoc. `mechanism_ref` holds the sandbox
    # **id**, not this, because `list_running/0` returns ids and the two must
    # agree or reconciliation treats every live sandbox as an orphan.
    attribute :node_name, :string do
      allow_nil?(true)
      public?(true)
    end

    attribute :cookie_ref, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute(:os_pid, :integer, public?: true)

    # The memory this placement reserved on its gateway, which a release
    # returns. `nil` on rows placed before it was recorded.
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
    # Written out rather than `defaults([:read])` only so it can carry a
    # description.
    #
    # ⚠️ The pagination block is what the default expansion sets: drop it and
    # this action silently stops paginating.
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
      description("Records the larger memory a running sandbox now reserves (`sandbox/FR-288`).")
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
