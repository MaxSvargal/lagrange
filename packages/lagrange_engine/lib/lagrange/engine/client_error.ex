defmodule Lagrange.Engine.ClientError do
  @moduledoc """
  A browser error the platform saw: in a preview Studio framed, in a render
  the platform took, or in Studio itself.

  Telemetry about a tenant, not a tenant's data: tenants have no read of it,
  operators read it across tenants, and the platform purges it thirty days
  after it was last seen.

  ## One row per error, page and window

  `:report` is an upsert on `(tenant_id, fingerprint, page_url, window_start)`.
  A repeat adds its counts to the row it belongs to, as one atomic statement,
  so a loop that throws a thousand times is one row and a count.
  The fingerprint and the window are
  `Lagrange.Engine.ClientError.ReportShape`'s.

  ## Nothing in a report names its owner

  `:report` accepts the variant and run its caller derived, and no tenant: the
  tenant is the caller's scope's. Studio derives the variant and run from the
  canvas item it placed, never from the report's body
  (`LagrangeWeb.Shell.Live.ErrorPane`).
  """
  use Ash.Resource,
    domain: Lagrange.Engine,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    extensions: [AshOban, Lagrange.Resource, Lagrange.Resource.OperatorAccess],
    authorizers: [Ash.Policy.Authorizer]

  @sources [:preview, :render, :studio]

  @doc "Where a browser error can come from."
  @spec sources() :: [atom()]
  def sources, do: @sources

  postgres do
    table("client_errors")

    custom_indexes do
      index([:tenant_id, :id], name: "client_errors_tenant_id_id_index", concurrently: true)
      # The daily purge's scan.
      index([:last_seen_at])
    end
  end

  oban do
    triggers do
      # Daily, across every tenant, including
      # a suspended or offboarded one: the clock runs from the last sighting,
      # whoever the tenant is now.
      trigger :purge_stale do
        action(:purge_stale)
        read_action(:stale)
        use_tenant_from_record?(true)
        scheduler_cron("17 3 * * *")
        # The filter depends on the time, so no keyset carries across batches.
        stream_with(:full_read)
        actor_persister(:none)
        queue(:trigger_convergence)
        worker_module_name(Lagrange.Engine.ClientError.AshOban.Worker.PurgeStale)
        scheduler_module_name(Lagrange.Engine.ClientError.AshOban.Scheduler.PurgeStale)
      end
    end
  end

  tenant_isolation do
    isolated?(true)
  end

  tenant_content do
    key(:tenant_id)
  end

  policies do
    # The operator and platform-admin bypasses are prepended by
    # `Lagrange.Resource.OperatorAccess`.
    bypass AshOban.Checks.AshObanInteraction do
      authorize_if(always())
    end

    # Studio reports for the scope it holds. The tenant is set from that
    # scope, so a row can only be written under the caller's own tenant.
    policy action(:report) do
      authorize_if(expr(tenant_id == ^context(:tenant_id)))
    end

    # Tenants have no read: a browser error is the platform's telemetry.
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :tenant_id, :uuid do
      allow_nil?(false)
      public?(true)
    end

    attribute :source, :atom do
      allow_nil?(false)
      public?(true)
      constraints(one_of: @sources)
    end

    attribute :fingerprint, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute :message, :string do
      allow_nil?(false)
      public?(true)
      constraints(trim?: false, allow_empty?: true)
    end

    attribute :stack, :string do
      public?(true)
      constraints(trim?: false)
    end

    attribute :truncated?, :boolean do
      allow_nil?(false)
      public?(true)
      default(false)
    end

    attribute :page_url, :string do
      allow_nil?(false)
      public?(true)
      constraints(trim?: false, allow_empty?: true)
    end

    attribute(:user_agent, :string, public?: true, constraints: [trim?: false])
    attribute(:variant_id, :uuid, public?: true)
    attribute(:run_id, :uuid, public?: true)

    attribute :window_start, :utc_datetime_usec do
      allow_nil?(false)
      public?(true)
    end

    attribute :count, :integer do
      allow_nil?(false)
      public?(true)
      default(0)
      constraints(min: 0)
    end

    attribute :dropped_count, :integer do
      allow_nil?(false)
      public?(true)
      default(0)
      constraints(min: 0)
    end

    attribute :first_seen_at, :utc_datetime_usec do
      allow_nil?(false)
      public?(true)
    end

    attribute :last_seen_at, :utc_datetime_usec do
      allow_nil?(false)
      public?(true)
    end

    create_timestamp(:inserted_at)
  end

  actions do
    read :read do
      description("""
      Every tenant's errors. Global, because the one reader is the admin's
      list, which spans tenants and names none; the
      policies refuse every tenant, so only a platform admin reads at all.
      """)

      primary?(true)
      multitenancy(:allow_global)
      pagination(offset?: true, keyset?: true, required?: false, countable: true)
    end

    read :stale do
      description("Every error last seen more than thirty days ago, in any tenant.")
      multitenancy(:allow_global)
      filter(expr(last_seen_at < ago(30, :day)))
      pagination(keyset?: true, required?: false)
    end

    create :report do
      description("""
      Records one report, or adds its counts to the row its error, page and
      window already have.
      """)

      accept([:source, :message, :stack, :page_url, :user_agent, :variant_id, :run_id])

      argument :count, :integer do
        allow_nil?(false)
        constraints(min: 0)
      end

      argument :dropped, :integer do
        allow_nil?(false)
        constraints(min: 0)
      end

      upsert?(true)
      upsert_identity(:one_row_per_window)
      upsert_fields([:last_seen_at])

      change(Lagrange.Engine.ClientError.Changes.ShapeReport)
      change(atomic_update(:count, expr(count + ^arg(:count))))
      change(atomic_update(:dropped_count, expr(dropped_count + ^arg(:dropped))))
    end

    destroy :purge_stale do
      description("Removes one stale error; the daily trigger's action.")
      require_atomic?(false)
    end
  end

  identities do
    identity(:one_row_per_window, [:tenant_id, :fingerprint, :page_url, :window_start])
  end

  multitenancy do
    strategy(:attribute)
    attribute(:tenant_id)
  end
end
