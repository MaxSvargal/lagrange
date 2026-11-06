defmodule Lagrange.Hosting.Routing.AuthorizationRecord do
  @moduledoc """
  The recorded outcome of a certificate authorization check.

  The primary diagnostic for "why is my domain not working" -- the only
  one, since the `ask` endpoint deliberately tells the caller nothing
  beyond a status code. The reason is recorded but never returned:
  returning it would tell a prober which hostnames the platform serves
  and something about their tenants' status.

  No foreign key to `DomainRegistration`: most refusals concern hostnames
  with no registration at all, so a required foreign key would make the
  commonest refusal unrecordable. The link is soft, on `hostname`, and
  `tenant_id`/`environment_id` are nullable.

  `:lookup_failed` means the platform could not determine the answer and
  refused. A rising rate signals an attack or a database problem turning
  away legitimate visitors -- otherwise silent, since a refused handshake
  produces no application log anywhere else.

  A row is written for every handshake against an unseen domain, so
  pointing many hostnames at the platform generates rows at will.
  Retention bounds a write-amplification vector, not just housekeeping:
  `:prune` runs hourly from the resource's schedule and removes records older
  than `config :lagrange_hosting, Lagrange.Hosting.Routing, retention_days:`, 30 by default
  (`routing/FR-031`, `platform/FR-026`), across every tenant.
  """
  @moduledoc tier: :public
  use Ash.Resource,
    domain: Lagrange.Hosting.Routing,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource, AshOban]

  @retention_days 30
  @day 24 * 60 * 60

  @doc "The configured retention window, in days."
  @spec retention_days() :: pos_integer()
  def retention_days,
    do:
      Lagrange.Config.get_env(:lagrange_hosting, Lagrange.Hosting.Routing, [])[:retention_days] ||
        @retention_days

  @doc "The time before which a record is expired: `days`, else the configured window, ago."
  @spec prune_cutoff(pos_integer() | nil) :: DateTime.t()
  def prune_cutoff(days \\ nil),
    do: DateTime.add(DateTime.utc_now(), -(days || retention_days()) * @day, :second)

  @doc "The arguments of one prune run; its count and its destroy share the cutoff."
  @spec prune_arguments() :: %{cutoff: DateTime.t()}
  def prune_arguments, do: %{cutoff: prune_cutoff()}

  @doc "How many records are older than `days`, else the configured window."
  @spec expired_count(pos_integer() | nil) :: non_neg_integer()
  def expired_count(days \\ nil) do
    __MODULE__
    |> Ash.Query.for_read(:expired, %{cutoff: prune_cutoff(days)}, authorize?: false)
    |> Ash.count!(authorize?: false)
  end

  postgres do
    table("authorization_records")
  end

  policies do
    bypass AshOban.Checks.AshObanInteraction do
      authorize_if(action(:prune_expired))
    end

    # A tenant sees records for its own domains only. Records with a null
    # `tenant_id` -- every unregistered-hostname refusal -- are therefore
    # platform-only, which is right: they concern domains no tenant owns.
    policy action_type(:read) do
      authorize_if(expr(not is_nil(^context(:tenant_id)) and tenant_id == ^context(:tenant_id)))
    end

    # Written by the `ask` endpoint, which runs with no actor and
    # so reaches this with `authorize?: false`. No tenant writes these.
    policy action_type(:create) do
      forbid_if(always())
    end
  end

  tenant_isolation do
    isolated?(true)
  end

  tenant_content do
    key(:tenant_id)
    kept("routing: TLS issuance audit, pruned by its own retention")
    unowned_rows("an unregistered hostname belongs to no organization")
  end

  oban do
    scheduled_actions do
      schedule :prune, "0 * * * *" do
        action(:prune_expired)
        queue(:hosting_reconcile)
        max_attempts(3)
        actor_persister(:none)

        worker_module_name(
          Lagrange.Hosting.Routing.AuthorizationRecord.AshOban.ActionWorker.Prune
        )
      end
    end
  end

  attributes do
    uuid_v7_primary_key(:id)

    # Recorded even when it matches no registration -- that is the common case.
    attribute :hostname, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute :decision, :atom do
      allow_nil?(false)
      public?(true)
      constraints(one_of: [:authorized, :refused])
    end

    # A closed set. Free text would let a caller write `"refused"`,
    # satisfying the type while destroying the distinguishability this
    # exists to provide.
    attribute :reason, :atom do
      allow_nil?(false)
      public?(true)

      constraints(
        one_of: [
          :authorized,
          :unregistered,
          :tenant_inactive,
          :registration_uncertain,
          :lookup_failed,
          :paced
        ]
      )
    end

    # Null for unregistered hostnames. See the moduledoc on the absent FK.
    attribute(:tenant_id, :uuid, public?: true)
    attribute(:environment_id, :uuid, public?: true)

    # The start of the aggregation window this row covers, not the
    # instant of one handshake. See `count` below and
    # `Lagrange.Hosting.Routing.AuthorizationLedger`.
    attribute :occurred_at, :utc_datetime_usec do
      allow_nil?(false)
      public?(true)
      default(&DateTime.utc_now/0)
    end

    # How many identical decisions this row stands for. The default is 1
    # so that a reader predating aggregation, or a direct write that
    # bypasses the ledger, still means one row, one decision.
    attribute :count, :integer do
      allow_nil?(false)
      public?(true)
      default(1)
      constraints(min: 1)
    end
  end

  actions do
    # Written out rather than `defaults([:read])` only to carry a
    # description; drop the pagination block and it silently stops
    # paginating.
    read :read do
      primary?(true)

      description("""
      Certificate authorization outcomes for the caller's tenant's domains. A
      refusal about a hostname no tenant has registered carries no `tenant_id`
      and is therefore platform-only.
      """)

      pagination(
        keyset?: true,
        offset?: true,
        countable: true,
        max_page_size: 250,
        required?: false
      )
    end

    # Strictly less than, matching `:prune`. A record whose `occurred_at` is
    # exactly the cutoff is inside the window, not expired.
    read :expired do
      description("""
      Records older than a cutoff, exclusive: `occurred_at` exactly at the cutoff
      is still inside the retention window. Exists so the prune and the count
      that grades it share one definition of expired.
      """)

      argument :cutoff, :utc_datetime_usec do
        allow_nil?(false)
      end

      filter(expr(occurred_at < ^arg(:cutoff)))
    end

    destroy :prune do
      description("Removes the records that occurred before `cutoff`, in every tenant.")

      argument :cutoff, :utc_datetime_usec do
        allow_nil?(false)
        default(&__MODULE__.prune_cutoff/0)
      end

      change(filter(expr(occurred_at < ^arg(:cutoff))))
    end

    action :prune_expired do
      description("""
      Counts the expired records, runs `:prune` at the same cutoff and reports
      the count as `[:lagrange, :routing, :authorization_records, :pruned]`; the
      `:prune` schedule calls it.
      """)

      run(
        {Lagrange.Resource.Actions.Prune,
         arguments: {__MODULE__, :prune_arguments, []},
         count: :expired,
         telemetry: [:lagrange, :routing, :authorization_records, :pruned]}
      )
    end

    create :record do
      description("""
      Writes one aggregated decision row. `occurred_at` is the window's start
      and `count` is how many decisions fell in it -- see
      `Lagrange.Hosting.Routing.AuthorizationLedger`, which is the only caller in the
      running system.
      """)

      accept([:hostname, :decision, :reason, :tenant_id, :environment_id, :occurred_at, :count])
    end
  end
end
