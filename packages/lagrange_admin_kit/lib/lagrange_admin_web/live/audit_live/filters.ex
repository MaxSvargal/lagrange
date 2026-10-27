defmodule LagrangeAdminWeb.AuditLive.Filters do
  @moduledoc """
  The audit log's three select filters. Operators and tenants are read
  through Ash as the signed-in operator, and actions are the declared set, so
  a screen without an operator lists none.
  """
  @moduledoc tier: :internal

  @doc "Every operator, by email."
  def operator_options(assigns) do
    Lagrange.Operators.Operator
    |> Ash.Query.select([:id, :email])
    |> Ash.Query.sort(:email)
    |> read(assigns)
    |> Enum.map(&{to_string(&1.email), &1.id})
  end

  @doc "Every tenant, by name."
  def tenant_options(assigns) do
    Lagrange.Tenancy.Tenant
    |> Ash.Query.select([:id, :name])
    |> Ash.Query.sort(:name)
    |> read(assigns)
    |> Enum.map(&{&1.name, &1.id})
  end

  @doc "Every action an entry can name."
  def action_options(%{current_user: %Lagrange.Operators.Operator{}}),
    do: Enum.map(Lagrange.Operators.Audit.actions(), &{&1, &1})

  def action_options(_assigns), do: []

  defp read(query, %{current_user: %Lagrange.Operators.Operator{} = operator}) do
    case Ash.read(query, actor: operator) do
      {:ok, rows} -> rows
      {:error, _error} -> []
    end
  end

  defp read(_query, _assigns), do: []

  defmodule Operator do
    @moduledoc "Filters the audit log by the operator who acted."
    @moduledoc tier: :internal
    use AshBackpex.Filters.Select

    @impl Backpex.Filter
    def label, do: "Operator"

    @impl Backpex.Filters.Select
    def prompt, do: "Any operator"

    @impl Backpex.Filters.Select
    def options(assigns), do: LagrangeAdminWeb.AuditLive.Filters.operator_options(assigns)
  end

  defmodule Tenant do
    @moduledoc "Filters the audit log by the tenant an act named."
    @moduledoc tier: :internal
    use AshBackpex.Filters.Select

    @impl Backpex.Filter
    def label, do: "Tenant"

    @impl Backpex.Filters.Select
    def prompt, do: "Any tenant"

    @impl Backpex.Filters.Select
    def options(assigns), do: LagrangeAdminWeb.AuditLive.Filters.tenant_options(assigns)
  end

  defmodule Action do
    @moduledoc "Filters the audit log by action."
    @moduledoc tier: :internal
    use AshBackpex.Filters.Select

    @impl Backpex.Filter
    def label, do: "Action"

    @impl Backpex.Filters.Select
    def prompt, do: "Any action"

    @impl Backpex.Filters.Select
    def options(assigns), do: LagrangeAdminWeb.AuditLive.Filters.action_options(assigns)
  end
end
