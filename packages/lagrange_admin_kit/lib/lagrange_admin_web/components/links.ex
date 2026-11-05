defmodule LagrangeAdminWeb.Links do
  @moduledoc """
  The links admin screens draw between records: a record's tenant to the
  tenant's page, and a browser error to its run.

  Each is a function component over `@item`, usable as a Backpex field's
  `render`. A tenant shows as the first eight characters of its id, with the
  whole id in its title.
  """
  @moduledoc tier: :public
  use Phoenix.Component
  use LagrangeAdminWeb, :verified_routes

  @doc "The item's `tenant_id` as a link to the tenant's page, or a dash."
  attr :item, :map, required: true
  attr :label, :string, default: nil, doc: "shown instead of the short id, when known"

  def tenant(assigns) do
    ~H"""
    <span>
      <.link
        :if={@item.tenant_id}
        navigate={~p"/tenants/#{@item.tenant_id}"}
        title={@item.tenant_id}
        data-link="tenant"
        class="link"
      >
        {@label || short(@item.tenant_id)}
      </.link>
      <span :if={is_nil(@item.tenant_id)}>—</span>
    </span>
    """
  end

  @doc "The run's page, or a dash for an error no run owns (a Studio error)."
  attr :item, :map, required: true

  def run(assigns) do
    ~H"""
    <span>
      <.link :if={@item.run_id} navigate={~p"/runs/#{@item.run_id}"} class="link">
        {short(@item.run_id)}
      </.link>
      <span :if={is_nil(@item.run_id)}>—</span>
    </span>
    """
  end

  @doc "The first eight characters of an id."
  def short(id), do: id |> to_string() |> String.slice(0, 8)
end
