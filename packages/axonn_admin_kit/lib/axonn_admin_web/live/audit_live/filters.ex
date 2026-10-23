defmodule AxonnAdminWeb.AuditLive.Filters do
  @moduledoc """
  The audit log's three select filters. Each one's options are read through
  Ash as the signed-in operator, so a screen without an operator lists none.
  """

  require Ash.Query

  alias Axonn.Operators.AuditEvent

  @doc "Every operator, by email."
  def operator_options(assigns) do
    Axonn.Operators.Operator
    |> Ash.Query.select([:id, :email])
    |> Ash.Query.sort(:email)
    |> read(assigns)
    |> Enum.map(&{to_string(&1.email), &1.id})
  end

  @doc """
  The tenants named by `resource`'s rows, sorted by name. `resource` is a
  resource or query with a `tenant_id`; the audit log by default.
  """
  def tenant_options(assigns, resource \\ AuditEvent) do
    ids =
      resource
      |> Ash.Query.filter(not is_nil(tenant_id))
      |> Ash.Query.distinct(:tenant_id)
      |> Ash.Query.select([:tenant_id])
      |> read(assigns)
      |> Enum.map(& &1.tenant_id)

    case ids do
      [] ->
        []

      ids ->
        Axonn.Tenancy.Tenant
        |> Ash.Query.filter(id in ^ids)
        |> Ash.Query.select([:id, :name])
        |> Ash.Query.sort(:name)
        |> read(assigns)
        |> Enum.map(&{&1.name, &1.id})
    end
  end

  @doc "The actions the log holds."
  def action_options(assigns) do
    AuditEvent
    |> Ash.Query.distinct(:action)
    |> Ash.Query.select([:action])
    |> read(assigns)
    # One row per action, so sorting in memory sorts a handful.
    |> Enum.map(& &1.action)
    |> Enum.sort()
    |> Enum.map(&{&1, &1})
  end

  defp read(query, %{current_user: %Axonn.Operators.Operator{} = operator}) do
    case Ash.read(query, actor: operator) do
      {:ok, rows} -> rows
      {:error, _error} -> []
    end
  end

  defp read(_query, _assigns), do: []

  defmodule Operator do
    @moduledoc "Filters the audit log by the operator who acted."
    use AshBackpex.Filters.Select

    @impl Backpex.Filter
    def label, do: "Operator"

    @impl Backpex.Filters.Select
    def prompt, do: "Any operator"

    @impl Backpex.Filters.Select
    def options(assigns), do: AxonnAdminWeb.AuditLive.Filters.operator_options(assigns)
  end

  defmodule Tenant do
    @moduledoc "Filters the audit log by the tenant an act named."
    use AshBackpex.Filters.Select

    @impl Backpex.Filter
    def label, do: "Tenant"

    @impl Backpex.Filters.Select
    def prompt, do: "Any tenant"

    @impl Backpex.Filters.Select
    def options(assigns), do: AxonnAdminWeb.AuditLive.Filters.tenant_options(assigns)
  end

  defmodule Action do
    @moduledoc "Filters the audit log by action."
    use AshBackpex.Filters.Select

    @impl Backpex.Filter
    def label, do: "Action"

    @impl Backpex.Filters.Select
    def prompt, do: "Any action"

    @impl Backpex.Filters.Select
    def options(assigns), do: AxonnAdminWeb.AuditLive.Filters.action_options(assigns)
  end
end
