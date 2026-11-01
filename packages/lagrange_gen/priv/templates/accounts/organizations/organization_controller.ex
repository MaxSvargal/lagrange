defmodule MyAppWeb.OrganizationController do
  use MyAppWeb, :controller

  alias MyApp.Accounts.Teams

  def index(conn, _params), do: signed_in(conn, &page(&1, &2, []))

  def create(conn, params) do
    signed_in(conn, fn conn, who ->
      case Teams.create(who.user, String.trim(to_string(params["name"]))) do
        {:ok, membership} ->
          conn |> put_session(:organization_id, membership.organization_id) |> redirect(to: "/")

        {:error, _error} ->
          page(conn, who, ["Give the organization a name."])
      end
    end)
  end

  def switch(conn, %{"id" => id}) do
    signed_in(conn, fn conn, who ->
      case Teams.switch(who.user, id) do
        {:ok, membership} ->
          conn |> put_session(:organization_id, membership.organization_id) |> redirect(to: "/")

        {:error, message} ->
          page(conn, who, [message])
      end
    end)
  end

  defp page(conn, who, errors) do
    render(conn, :index,
      memberships: Teams.memberships(who.user),
      current: who.organization_id,
      errors: errors
    )
  end

  defp signed_in(conn, act) do
    case conn.assigns.who do
      %{user: %{}} = who -> act.(conn, who)
      _visitor -> redirect(conn, to: "/sign-in")
    end
  end
end
