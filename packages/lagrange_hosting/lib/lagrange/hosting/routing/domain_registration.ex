defmodule Lagrange.Hosting.Routing.DomainRegistration do
  @moduledoc """
  A public hostname mapped to exactly one environment.

  One resource covers both platform-derived addresses and tenant-attached
  custom domains, because routing and certificate authorization treat
  them identically -- `kind` records which is which for the rules that
  do differ.

  Read before any tenant scope exists, structurally: the hostname is
  what determines the tenant, so data behind a scope could not answer
  the only question ever asked of it. `Lagrange.Hosting.Routing`'s moduledoc states
  the exception this creates and its bounds.

  `tenant_id` is denormalised from `environment → project → tenant`,
  because the `ask` endpoint answers mid-TLS-handshake in single-digit
  milliseconds and a two-join traversal is too slow for that budget. The
  column cannot go stale because projects belong to one tenant for life,
  so an environment never moves between tenants.

  Three states, not a boolean: authorization must refuse when a
  registration is in an uncertain or mid-change state, and a boolean
  cannot express mid-change. A domain being detached is neither cleanly
  active nor cleanly absent.

  | Status | Routes | Authorizes certificates |
  |---|---|---|
  | `active` | yes | yes, if the tenant is active |
  | `pending` | no | no |
  | `releasing` | no | no |
  """
  @moduledoc tier: :public
  use Ash.Resource,
    domain: Lagrange.Hosting.Routing,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [AshStateMachine, Lagrange.Resource, Lagrange.Resource.Verification]

  alias Lagrange.Hosting.Routing.Changes.MintVerificationToken
  alias Lagrange.Hosting.Routing.Changes.NormalizeHostname
  alias Lagrange.Hosting.Routing.Changes.SetStatusFromKind

  postgres do
    table("domain_registrations")

    custom_indexes do
      index([:tenant_id, :id],
        name: "domain_registrations_tenant_id_id_index",
        concurrently: true
      )

      index([:environment_id], name: "domain_registrations_environment_id_index")
    end
  end

  policies do
    # Platform work reaches these rows with `authorize?: false` -- notably the
    # `ask` endpoint's lookup, which runs with no actor at all because the
    # hostname is what will *produce* the scope.
    policy action_type(:read) do
      authorize_if(expr(tenant_id == ^context(:tenant_id)))
    end

    # Derived registrations are created by provisioning, never by a
    # tenant.
    #
    # On a create, `expr(kind == :derived)` never yields (there is no
    # persisted row), so `changing_attributes/1` reads the changeset
    # instead.
    #
    # On a create, `tenant_id` is caller input, so comparing it would
    # let tenant A route a hostname to tenant B's environment.
    # `OwnsEnvironment` checks the persisted environment's owner.
    policy action_type(:create) do
      forbid_if(changing_attributes(kind: [to: :derived]))
      authorize_if(Lagrange.Hosting.Routing.Checks.OwnsEnvironment)
    end

    # Update and destroy act on a persisted row, so a filter expression is
    # correct here -- and `kind` comes from the row rather than from input.
    policy action_type([:update, :destroy]) do
      forbid_if(expr(kind == :derived))
      authorize_if(expr(tenant_id == ^context(:tenant_id)))
    end
  end

  # `state_attribute :status`: the extension's default is `:state`, and
  # omitting it would give this resource two lifecycle columns.
  #
  # `:pending` is an `extra_state` so it is a declared member of the
  # closed set. Only `attach` (a `create`) writes it, via
  # `SetStatusFromKind`; no transition targets it.
  state_machine do
    initial_states([:pending])
    default_initial_state(:pending)
    extra_states([:pending])
    state_attribute(:status)

    transitions do
      # `:pending` is a real source: `detach` runs on a `:custom` row
      # that is still `:pending`.
      transition(:detach, from: [:pending, :active], to: :releasing)
      transition(:mark_verified, from: :pending, to: :active)
    end
  end

  tenant_isolation do
    isolated?(true)
  end

  tenant_content do
    key(:tenant_id)
  end

  verification do
    outcomes(:read, [:ok])
    outcomes(:by_hostname, [:ok])
    outcomes(:for_environment, [:ok])
    outcomes(:for_environments, [:ok])
    outcomes(:unverified_before, [:ok])
    outcomes(:attach, [:ok, :forbidden, {:invalid, :hostname}])
    ensures(:attach, {Lagrange.Hosting.Routing.Ensures, :attached?})
    outcomes(:mark_verified, [:ok, :forbidden, {:invalid, :kind}, {:invalid, :status}])
    ensures(:mark_verified, {Lagrange.Hosting.Routing.Ensures, :verified?})
    outcomes(:detach, [:ok, :forbidden, {:invalid, :status}])
    ensures(:detach, {Lagrange.Hosting.Routing.Ensures, :released?})
    outcomes(:destroy, [:ok, :forbidden])
    outcomes(:expire_unverified, [:ok, :forbidden, {:invalid, :kind}, {:invalid, :status}])
    transition(:expire_unverified, from: [:pending])

    state(:pending_custom, kind: :custom, status: :pending, verification_token: :unique)
    state(:active_custom, kind: :custom, status: :active, verification_token: :unique)
    state(:active_derived, kind: :derived, status: :active)

    state(:released_custom,
      kind: :custom,
      status: :releasing,
      released_at: DateTime.from_unix!(0, :microsecond)
    )
  end

  attributes do
    uuid_v7_primary_key(:id)

    # Normalised by `NormalizeHostname` *before* the unique index sees it, so
    # `Example.COM` and `example.com` collide rather than becoming two routes to
    # two tenants.
    attribute :hostname, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute :kind, :atom do
      allow_nil?(false)
      public?(true)
      constraints(one_of: [:derived, :custom])
    end

    attribute :status, :atom do
      allow_nil?(false)
      public?(true)
      default(:pending)
      constraints(one_of: [:active, :pending, :releasing])
    end

    # Denormalised from the environment -- see the moduledoc.
    attribute :tenant_id, :uuid do
      allow_nil?(false)
      public?(true)
    end

    attribute(:attached_at, :utc_datetime_usec, public?: true)
    attribute(:released_at, :utc_datetime_usec, public?: true)

    # `status` cannot answer when: the expiry sweep, an operator asking
    # why a certificate was authorized, and `kind: :derived` (`:active`,
    # never verified) all need the observation's date.
    #
    # Nil means unverified: "no evidence" is the honest value for every derived
    # registration and every custom one before its first check.
    attribute(:verified_at, :utc_datetime_usec, public?: true)

    # The apex/TXT fallback's challenge secret. Minted per REGISTRATION by
    # `Lagrange.Hosting.Routing.Changes.MintVerificationToken`, which states why that is
    # the unit rather than the tenant or the hostname.
    #
    # Not `sensitive?`: the customer has to publish this value in their own
    # public DNS for it to do anything, and redacting it would hide it from the
    # Studio page whose whole job is to show it to them.
    attribute(:verification_token, :string, public?: true)

    create_timestamp(:inserted_at)
    update_timestamp(:updated_at)
  end

  relationships do
    belongs_to :environment,
               Lagrange.Hosting.Environment do
      allow_nil?(false)
      public?(true)
    end
  end

  actions do
    # Written out rather than `defaults([:read])` only to carry a
    # description; drop the pagination block and it silently stops
    # paginating.
    read :read do
      primary?(true)

      description("""
      Hostnames registered to the caller's tenant. The `ask` endpoint's own
      lookup does not come through here with an actor: the hostname is what
      produces the scope, so that read runs unauthorized.
      """)

      pagination(
        keyset?: true,
        offset?: true,
        countable: true,
        max_page_size: 250,
        required?: false
      )
    end

    # Written out for the same reason as `:read` above. Both flags below
    # are what the `defaults` expansion sets and a hand-written destroy
    # does not: Ash 3 defaults `require_atomic?` and `atomic_upgrade?`
    # to `true`.
    destroy :destroy do
      primary?(true)
      description("Removes a hostname registration, and with it the route it named.")
      require_atomic?(false)
      atomic_upgrade?(false)
    end

    read :by_hostname do
      description("The `ask` endpoint's lookup. Runs un-scoped by design (R3).")
      get?(true)
      argument(:hostname, :string, allow_nil?: false)
      prepare(build(limit: 1))
      filter(expr(hostname == ^arg(:hostname)))
    end

    read :for_environment do
      description("""
      Every hostname still routing to one environment. Released registrations
      are excluded by their `released_at`: detaching retains the row as history
      rather than deleting it, so filtering here is what keeps a detached
      hostname out of the answer.
      """)

      argument(:environment_id, :uuid, allow_nil?: false)
      filter(expr(environment_id == ^arg(:environment_id) and is_nil(released_at)))
    end

    read :for_environments do
      description("""
      `:for_environment` for several environments in one read, so a surface
      listing a project's environments does not read once per environment.
      Released registrations are excluded the same way.
      """)

      argument(:environment_ids, {:array, :uuid}, allow_nil?: false)
      filter(expr(environment_id in ^arg(:environment_ids) and is_nil(released_at)))
    end

    create :attach do
      description("""
      Attach a hostname to an environment (`FR-003`, `FR-004`).

      A tenant-supplied hostname attaches **unverified**. `hostname` is caller
      input, so registering it records an intent to serve the name and is not
      evidence of controlling it; until the platform has independently observed
      that the name is directed at this registration's own environment,
      `Authorize.decide/1` refuses to authorize a certificate for it. A
      platform-derived hostname attaches active instead: the platform minted
      the name and owns the zone, so there is nobody else to prove anything to.

      `Lagrange.Hosting.Routing.Changes.SetStatusFromKind` is what makes that split, and
      records why it reads the changeset rather than a filter expression.
      """)

      accept([:hostname, :kind, :environment_id, :tenant_id])

      change(NormalizeHostname)
      change(SetStatusFromKind)
      change(MintVerificationToken)
      change(set_attribute(:attached_at, &DateTime.utc_now/0))
    end

    update :mark_verified do
      description("""
      Promotes a custom registration whose control has been proven, and is the
      **only** path to active after attach.

      It takes no arguments on purpose. The action is a state transition; the
      observation that justifies it is made by `Lagrange.Hosting.Routing.Verify` against
      DNS, in a worker. An evidence argument here would be a value the resource
      cannot check — the mistake `attach` already makes with `hostname`, and the
      one this whole change exists to correct.

      ⚠️ The two validations are the gate itself, not tidiness, and they are
      validations rather than policies because the verifier runs with
      `authorize?: false` — a policy would not be consulted at all. Refusing a
      derived registration keeps a never-verified row from being stamped as
      verified; refusing an already-active one keeps this from being a way to
      refresh `verified_at` without re-observing anything.
      """)

      require_atomic?(false)

      validate(attribute_equals(:kind, :custom),
        message: "only a tenant-supplied hostname is verified"
      )

      validate(attribute_equals(:status, :pending),
        message: "only a pending registration is promoted by verification"
      )

      change({Lagrange.Resource.Changes.RequireState, state: :pending})
      change(transition_state(:active))
      change(set_attribute(:verified_at, &DateTime.utc_now/0))
    end

    read :unverified_before do
      description("""
      Registrations still awaiting proof that were attached before `cutoff`,
      exclusive at the boundary — the expiry sweep's read half.

      Declared as an action rather than assembled at the call site so that the
      sweep and any test grading it share one definition of "unverified for too
      long", the way `AuthorizationRecord`'s `:expired` does for retention.

      ⚠️ Filters `inserted_at` rather than `attached_at`. The two are written in
      the same transaction and are the same instant in practice, but
      `attached_at` is a plain nullable attribute and `inserted_at` is a
      `create_timestamp` — and a null on the left of `<` is neither true nor
      false, so a row with no `attached_at` would never be selected and would
      hold its hostname forever. The failure direction matters here: this sweep
      is what bounds the denial-of-service on the namespace.
      """)

      argument :cutoff, :utc_datetime_usec do
        allow_nil?(false)
      end

      filter(expr(status == :pending and kind == :custom and inserted_at < ^arg(:cutoff)))
    end

    update :detach do
      description("Stop routing and withdraw certificate authorization (`FR-003`).")
      require_atomic?(false)

      change(transition_state(:releasing))
      change(set_attribute(:released_at, &DateTime.utc_now/0))
    end

    destroy :expire_unverified do
      description("""
      Destroys a registration that never proved control, freeing its hostname
      for re-attachment on the same terms as any other released hostname.

      The unique index on `hostname` means an unverified registration denies
      that name to everyone else, its rightful owner included. This is what
      bounds that denial. It is a **named** destroy rather than the generic one
      so "expired for want of verification" stays distinguishable from
      "detached" in policy and in audit, and so an expiry sweep cannot quietly
      become a raw `Ash.destroy/2` that also reaps verified rows.

      ⚠️ The two validations are why that last sentence is enforced rather than
      hoped for: the sweep runs with `authorize?: false`, so the policy block's
      derived-row refusal is not consulted, and only these stand between a
      widened filter and a working customer domain being destroyed.
      """)

      require_atomic?(false)

      validate(attribute_equals(:kind, :custom),
        message: "a platform-derived registration does not expire for want of verification"
      )

      validate(attribute_equals(:status, :pending),
        message: "only a pending registration expires for want of verification"
      )
    end
  end

  identities do
    # This enforcement must be at the database: two concurrent attach
    # requests for the same hostname both pass a check-then-act in
    # application code and both commit. The result is one public
    # hostname with two registrations pointing at two environments --
    # a cross-tenant routing breach, not a duplicate-row annoyance.
    identity(:unique_hostname, [:hostname])
  end
end
