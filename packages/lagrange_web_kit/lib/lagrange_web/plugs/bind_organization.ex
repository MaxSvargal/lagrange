defmodule LagrangeWeb.Plugs.BindOrganization do
  @moduledoc """
  Guards every organization-scoped request on the session's binding.

  Runs before `LagrangeWeb.Plugs.LoadScope`: this plug decides whether a scope may
  be built for this organization at all; `LoadScope` builds it.

    * No authenticated user -- passes through. `LagrangeWeb.Plugs.RequireUser`
      runs first in the pipeline, so this clause is unreachable as routed.
    * Session names no organization -- redirected to `/organizations`, never
      served an empty organization-scoped surface.
    * Session names an organization the user is not a member of -- `403` with
      a stated reason, distinct from the unbound case.

  It re-checks on every request, since a membership can end inside a session.
  The same memberships read answers `:organizations`, the header switcher's
  list, which `LagrangeWeb.Live.MembershipHook` reuses on the dead render.
  """
  @moduledoc tier: :internal, facade: LagrangeWeb.Shell.Router
  @behaviour Plug

  import Plug.Conn
  import Phoenix.Controller, only: [redirect: 2]

  alias Lagrange.Accounts.Binding

  @impl Plug
  def init(opts), do: opts

  @impl Plug
  def call(%{assigns: %{current_user: user}} = conn, _opts) when not is_nil(user) do
    case get_session(conn, "tenant_id") do
      nil ->
        conn
        |> remember_path()
        |> redirect(to: "/organizations")
        |> halt()

      tenant_id ->
        case Binding.verify_organizations(user, tenant_id) do
          {:ok, organizations} -> assign(conn, :organizations, organizations)
          {:error, reason} -> refuse(conn, reason)
        end
    end
  end

  def call(conn, _opts), do: conn

  defp remember_path(%{method: "GET"} = conn),
    do: put_session(conn, :return_to, Phoenix.Controller.current_path(conn))

  defp remember_path(conn), do: conn

  # Mirrors `LagrangeWeb.Plugs.LoadScope`'s refusal: a status plus a header
  # naming the reason.
  defp refuse(conn, reason) do
    conn
    |> put_resp_header("x-axonn-binding-error", to_string(reason))
    |> send_resp(403, "You are not a member of this organization.")
    |> halt()
  end
end
