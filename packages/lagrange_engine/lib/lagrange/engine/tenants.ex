defmodule Lagrange.Engine.Tenants do
  @moduledoc """
  Who a run is for, and how to reach them (`engine/FR-442`): the tenant's
  settings, the active tenants, the house tenant, the operators who author
  evals and profiles, and the person told when a run fails.

  `config :lagrange_engine, Lagrange.Engine, tenants:` names the implementation.
  """
  @moduledoc tier: :extension

  @type tenant :: %{required(:id) => term(), optional(atom()) => term()}

  @callback fetch(id :: term()) :: {:ok, tenant()} | {:error, term()}
  @callback fetch!(id :: term(), fields :: [atom()]) :: tenant()
  @callback active() :: [term()]
  @callback active?(id :: term()) :: boolean()
  @callback house_tenant_id() :: term() | nil
  @callback ensure(id :: term(), name :: String.t()) :: term()
  @callback operator(id :: term()) :: {:ok, struct()} | {:error, term()}
  @callback operator_by_email(email :: String.t()) :: {:ok, struct()} | {:error, term()}
  @callback notify_run_failure(%{run_id: term(), project_id: term(), tenant_id: term()}) ::
              {:ok, term()} | {:error, term()}

  @doc "The tenant, read without an actor."
  def fetch(id), do: call(:fetch, [id])

  @doc "The tenant's `fields`; raises when there is no such tenant."
  def fetch!(id, fields), do: call(:fetch!, [id, fields])

  @doc "The ids of the tenants whose runs may proceed."
  def active, do: call(:active, [])

  @doc "Whether the tenant `id`'s runs may proceed."
  def active?(id), do: call(:active?, [id])

  @doc "The house tenant's id, or `nil` when there is none yet."
  def house_tenant_id, do: call(:house_tenant_id, [])

  @doc "The id of the tenant `id`, made active under `name` when there is none."
  def ensure(id, name), do: call(:ensure, [id, name])

  def operator(id), do: call(:operator, [id])
  def operator_by_email(email), do: call(:operator_by_email, [email])

  @doc "Tells the tenant's people that a run failed; queued, once per failure."
  def notify_run_failure(failure), do: call(:notify_run_failure, [failure])

  defp call(callback, args), do: Lagrange.Engine.Binding.call(:tenants, callback, args)

  defmodule WithWork do
    @moduledoc """
    `AshOban.ListTenants` over the active tenants holding work for a trigger
    (`engine/FR-546`, `engine/FR-548`, `tenancy/FR-018`). The database answers the
    trigger's own read with one row per tenant, so neither an idle tenant nor a backlog
    adds a row.

    It drops the read's `after_action` hooks. A check made after the query, such as
    `Lagrange.Engine.Run.Preparations.NoSandboxHeld`, belongs to the tenant's own
    pass, which makes it for every run. So a tenant may be listed and its pass find
    nothing, but a tenant holding work is never left out.

    Options: `:resource` and `:read`, the trigger's own.
    """
    @moduledoc tier: :internal
    @behaviour AshOban.ListTenants

    @impl AshOban.ListTenants
    def list_tenants(opts) do
      active = MapSet.new(Lagrange.Engine.Tenants.ActiveCache.active())

      opts[:resource]
      |> Ash.Query.for_read(opts[:read], %{}, authorize?: false)
      |> Ash.Query.unset([:sort, :select, :after_action])
      |> Ash.Query.distinct(:tenant_id)
      |> Ash.Query.select(:tenant_id)
      |> Ash.read!()
      |> Enum.map(& &1.tenant_id)
      |> Enum.filter(&MapSet.member?(active, &1))
    end
  end
end
