defmodule Lagrange.Integrations.ExchangeLogEntry do
  @moduledoc """
  One outside call made with a log context (`platform/FR-284`): the
  organization, the connection and message it names, the operation, the
  request and response summaries (redacted, at most 4 KB of body each), the
  duration and the outcome. Written by `Lagrange.Integrations.ExchangeLog`
  outside the caller's transaction; never updated. Members of the
  organization read it a page at a time (`platform/FR-287`); entries are
  pruned after `config :lagrange_kernel, Lagrange.Integrations,
  exchange_log_retention_days:`, 30 days by default.
  """
  @moduledoc tier: :internal
  use Ash.Resource,
    otp_app: :lagrange_kernel,
    domain: Lagrange.Integrations,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource.OperatorAccess, Lagrange.Resource, AshOban]

  alias Lagrange.Accounts.Checks.{ActorIsOrganizationMember, ProductAllows}

  @retention_days 30

  @type t :: %__MODULE__{}

  postgres do
    table("integration_exchanges")

    custom_indexes do
      index([:tenant_id, :id],
        name: "integration_exchanges_tenant_id_id_index",
        concurrently: true
      )

      index([:tenant_id, :connection_id, :id], concurrently: true)
      index([:tenant_id, :message_ref, :id], concurrently: true)
      index([:inserted_at], all_tenants?: true, concurrently: true)
    end
  end

  policies do
    bypass AshOban.Checks.AshObanInteraction do
      authorize_if(action(:prune_expired))
    end

    policy action_type(:read) do
      authorize_if(expr(tenant_id == ^context(:tenant_id)))
    end

    policy action([:for_connection, :for_message]) do
      authorize_if({ProductAllows, member: ActorIsOrganizationMember})
    end
  end

  tenant_isolation do
    isolated?(true)
  end

  tenant_content do
    key(:tenant_id)
  end

  oban do
    scheduled_actions do
      schedule :prune, "47 3 * * *" do
        action(:prune_expired)
        queue(:effects)
        max_attempts(3)
        actor_persister(:none)
        worker_module_name(Lagrange.Integrations.ExchangeLogEntry.AshOban.ActionWorker.Prune)
      end
    end
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :tenant_id, :uuid do
      allow_nil?(false)
      public?(true)
    end

    attribute :connection_id, :uuid do
      allow_nil?(true)
      public?(true)
    end

    attribute :message_ref, :string do
      allow_nil?(true)
      public?(true)
    end

    attribute :operation, :atom do
      allow_nil?(false)
      public?(true)
    end

    attribute :request, :map do
      allow_nil?(false)
      public?(true)
      description("Method, URL, headers and a body excerpt, redacted.")
    end

    attribute :response, :map do
      allow_nil?(true)
      public?(true)
      description("Status, headers and a body excerpt, redacted; nil when nothing answered.")
    end

    attribute :duration_ms, :integer do
      allow_nil?(false)
      public?(true)
    end

    attribute :outcome, :atom do
      allow_nil?(false)
      public?(true)
      constraints(one_of: [:ok, :unreachable, :unauthorized, :too_large, :refused])
    end

    create_timestamp(:inserted_at)
  end

  actions do
    read :read do
      description("Entries in the caller's organization.")
      primary?(true)
    end

    read :for_connection do
      description("A connection's entries, newest first, a page at a time.")

      argument :tenant_id, :uuid do
        allow_nil?(false)
      end

      argument :connection_id, :uuid do
        allow_nil?(false)
      end

      filter(expr(tenant_id == ^arg(:tenant_id) and connection_id == ^arg(:connection_id)))
      prepare(build(sort: [inserted_at: :desc, id: :desc]))
      pagination(keyset?: true, default_limit: 50, required?: true)
    end

    read :for_message do
      description("A message's entries, newest first, a page at a time.")

      argument :tenant_id, :uuid do
        allow_nil?(false)
      end

      argument :message_ref, :string do
        allow_nil?(false)
      end

      filter(expr(tenant_id == ^arg(:tenant_id) and message_ref == ^arg(:message_ref)))
      prepare(build(sort: [inserted_at: :desc, id: :desc]))
      pagination(keyset?: true, default_limit: 50, required?: true)
    end

    create :record do
      description("Records one outside call; the platform's call path writes it.")

      accept([
        :tenant_id,
        :connection_id,
        :message_ref,
        :operation,
        :request,
        :response,
        :duration_ms,
        :outcome
      ])
    end

    destroy :prune do
      description("Removes the entries recorded before `cutoff`.")

      argument :cutoff, :utc_datetime_usec do
        allow_nil?(false)
        default(&__MODULE__.prune_cutoff/0)
      end

      change(filter(expr(inserted_at < ^arg(:cutoff))))
    end

    action :prune_expired do
      description("Runs `:prune` at the retention age; the `:prune` schedule calls it.")
      run(Lagrange.Resource.Actions.Prune)
    end
  end

  multitenancy do
    strategy(:attribute)
    attribute(:tenant_id)
    # The prune runs over every organization.
    global?(true)
  end

  @doc "The time before which entries are pruned."
  @spec prune_cutoff() :: DateTime.t()
  def prune_cutoff do
    days =
      Lagrange.Config.get_env(:lagrange_kernel, Lagrange.Integrations, [])[
        :exchange_log_retention_days
      ] || @retention_days

    DateTime.add(DateTime.utc_now(), -days * 24 * 60 * 60, :second)
  end
end
