defmodule LagrangeAdminWeb.UserLive.Badges do
  @moduledoc "How the user list shows a person's organizations and lock."
  @moduledoc tier: :internal
  use Phoenix.Component

  @doc "The organizations the person belongs to, by name."
  def organizations(assigns) do
    assigns = assign(assigns, :names, assigns.item.organization_names || [])

    ~H"""
    <span>
      <span :if={@names == []} class="text-base-content/50">none</span>
      <span :for={name <- @names} class="badge badge-ghost badge-sm mr-1">{name}</span>
    </span>
    """
  end

  @doc "A badge on a locked account, and nothing on one that can sign in."
  def lock(assigns) do
    ~H"""
    <span>
      <span :if={@item.sign_in_locked_at} class="badge badge-error badge-sm">Locked</span>
    </span>
    """
  end
end
