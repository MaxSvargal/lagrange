defmodule Lagrange.Observability.FunnelEvent do
  @moduledoc """
  One funnel step reached (`observability/FR-008`), written in the
  transaction of the action that reached it: identifiers only, no content.
  """
  use Ash.Resource,
    domain: Lagrange.Observability,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource.OperatorAccess, Lagrange.Resource]

  postgres do
    table("observability_funnel_events")

    custom_indexes do
      index([:funnel, :step, :tenant_id],
        name: "observability_funnel_events_funnel_step_tenant_id_index"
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
    reason("platform counts read by operators, never by a tenant")
  end

  tenant_content do
    key(:tenant_id)
    kept("observability/FR-008: a funnel step and an opaque subject id, no content")
    unowned_rows("a step reached by a platform action names no organization")
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :funnel, :atom do
      allow_nil?(false)
      public?(true)
    end

    attribute :step, :atom do
      allow_nil?(false)
      public?(true)
    end

    attribute :actor_kind, :atom do
      allow_nil?(false)
      public?(true)
      default(:other)
      constraints(one_of: [:user, :operator, :system, :none, :other])
    end

    attribute(:subject_id, :string, public?: true)
    attribute(:tenant_id, :uuid, public?: true)

    create_timestamp(:inserted_at)
  end

  actions do
    read :read do
      description("Every funnel row; operators only.")
      primary?(true)
    end

    create :record do
      description("Records one funnel step in the caller's transaction.")
      accept([:funnel, :step, :actor_kind, :subject_id, :tenant_id])
    end
  end

  @doc "The `Lagrange.Resource` funnel store callback."
  @spec record(map()) :: {:ok, struct()} | {:error, term()}
  def record(row), do: Lagrange.Observability.record_funnel_step(row, authorize?: false)
end
