defmodule Lagrange.Hosting.Routing.PageSnapshot do
  @moduledoc """
  One page or asset of the static snapshot a sleeping environment is served
  from while it wakes (`sandbox/FR-330`, `sandbox/FR-331`).

  Shaped after `Lagrange.Hosting.Routing.CrawlerFile`: no `multitenancy` block
  and a denormalised `tenant_id`, because `Lagrange.Hosting.Web.ColdStart`
  reads it by hostname before any tenant context exists.
  `Lagrange.Hosting.Routing.SnapshotCapture` writes the set.
  """
  @moduledoc tier: :internal
  use Ash.Resource,
    domain: Lagrange.Hosting.Routing,
    data_layer: AshPostgres.DataLayer,
    fragments: [Lagrange.Resource.PlatformRepo],
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Lagrange.Resource]

  require Ash.Query

  postgres do
    table("page_snapshots")

    custom_indexes do
      index([:tenant_id, :id], name: "page_snapshots_tenant_id_id_index", concurrently: true)
    end

    references do
      reference(:environment, on_delete: :delete)
    end
  end

  policies do
    policy action_type(:read) do
      authorize_if(expr(tenant_id == ^context(:tenant_id)))
    end

    # Through `OwnsEnvironment`: on a create `tenant_id` is caller input.
    policy action_type(:create) do
      authorize_if(Lagrange.Hosting.Routing.Checks.OwnsEnvironment)
    end

    policy action_type([:update, :destroy]) do
      authorize_if(expr(tenant_id == ^context(:tenant_id)))
    end
  end

  tenant_isolation do
    isolated?(true)
  end

  tenant_content do
    key(:tenant_id)
  end

  attributes do
    uuid_v7_primary_key(:id)

    attribute :tenant_id, :uuid do
      allow_nil?(false)
      public?(true)
    end

    attribute :path, :string do
      allow_nil?(false)
      public?(true)
      constraints(trim?: false)
    end

    attribute :content_type, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute :body, :binary do
      allow_nil?(false)
      public?(true)
    end

    attribute :captured_at, :utc_datetime_usec do
      allow_nil?(false)
      public?(true)
    end
  end

  relationships do
    belongs_to :environment,
               Lagrange.Hosting.Environment do
      allow_nil?(false)
      public?(true)
    end
  end

  actions do
    destroy :destroy do
      primary?(true)
      description("Removes one snapshot page.")
    end

    read :read do
      primary?(true)
      description("Snapshot pages belonging to the caller's tenant.")

      pagination(
        keyset?: true,
        offset?: true,
        countable: true,
        max_page_size: 250,
        required?: false
      )
    end

    read :page do
      description("The snapshot of one path of an environment, if it holds one.")
      get?(true)
      argument(:environment_id, :uuid, allow_nil?: false)
      argument(:path, :string, allow_nil?: false, constraints: [trim?: false])
      filter(expr(environment_id == ^arg(:environment_id) and path == ^arg(:path)))
    end

    read :for_environment do
      description("Every page of an environment's snapshot.")
      argument(:environment_id, :uuid, allow_nil?: false)
      filter(expr(environment_id == ^arg(:environment_id)))
    end

    create :capture do
      description("Stores one captured page. `SnapshotCapture` writes the whole set at once.")
      accept([:environment_id, :tenant_id, :path, :content_type, :body, :captured_at])
    end
  end

  identities do
    identity(:one_page_per_path, [:environment_id, :path])
  end

  @doc """
  Replaces an environment's snapshot with `pages` (maps of `path`,
  `content_type` and `body`) in one transaction; an empty list discards it.
  """
  @spec replace(String.t(), String.t() | nil, [map()]) :: :ok | {:error, term()}
  def replace(environment_id, tenant_id, pages) do
    captured_at = DateTime.utc_now()

    Ash.DataLayer.transaction(
      __MODULE__,
      fn ->
        discard!(environment_id)

        rows =
          Enum.map(
            pages,
            &Map.merge(&1, %{
              environment_id: environment_id,
              tenant_id: tenant_id,
              captured_at: captured_at
            })
          )

        %Ash.BulkResult{status: :success} =
          Ash.bulk_create(rows, __MODULE__, :capture,
            authorize?: false,
            return_errors?: true,
            stop_on_error?: true
          )

        :ok
      end
    )
    |> case do
      {:ok, :ok} -> :ok
      {:error, reason} -> {:error, reason}
    end
  end

  @doc "Discards an environment's snapshot."
  @spec discard(String.t()) :: :ok
  def discard(environment_id) do
    discard!(environment_id)
    :ok
  end

  defp discard!(environment_id) do
    __MODULE__
    |> Ash.Query.filter(environment_id == ^environment_id)
    |> Ash.bulk_destroy!(:destroy, %{},
      authorize?: false,
      strategy: [:atomic, :stream],
      return_errors?: true
    )
  end
end
