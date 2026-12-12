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
    * The product's authority no longer admits the person to it
      (`accounts/FR-060`) -- the session is unbound, the person stays signed
      in, and is sent to `/organizations` with the authority's message.
    * The organization asks for a new password -- the person is sent to
      `/account/password`, which brings them back to this page once a
      password passes (`web-shell/FR-424`); until then every request here is
      refused again.
    * The session went idle past the organization's limit
      (`accounts/FR-062`) -- it has ended; the person is sent to sign-in,
      which brings them back to this page.

  It re-checks on every request, since a membership can end inside a session.
  The same memberships read answers `:organizations`, the header switcher's
  list, which `LagrangeWeb.Live.MembershipHook` reuses on the dead render.
  """
  @moduledoc tier: :internal, facade: "LagrangeWeb.Router"
  @behaviour Plug

  use Gettext, backend: LagrangeWeb.Gettext

  import Plug.Conn
  import Phoenix.Controller, only: [redirect: 2, put_flash: 3]

  alias Lagrange.Accounts.Binding
  alias Lagrange.Accounts.BoundSessions

  @product_refusals [:refused_by_product]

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
          {:ok, organizations} ->
            conn
            |> assign(:organizations, organizations)
            |> seen(user, tenant_id)

          {:error, :password_change_required} ->
            conn
            |> remember_path()
            |> Phoenix.Controller.fetch_flash()
            |> put_flash(:info, refusal_message(:password_change_required))
            |> redirect(to: "/account/password")
            |> halt()

          {:error, reason} when reason in @product_refusals ->
            unbind(conn, user, tenant_id, reason)

          {:error, reason} ->
            refuse(conn, reason)
        end
    end
  end

  def call(conn, _opts), do: conn

  # The person's request on the bound session (`accounts/FR-062`).
  defp seen(conn, user, tenant_id) do
    case BoundSessions.seen(user, tenant_id, get_session(conn, "user_token")) do
      {:ok, _deadline} ->
        conn

      {:error, :idle} ->
        conn
        |> remember_path()
        |> delete_session("user_token")
        |> assign(:current_user, nil)
        |> Phoenix.Controller.fetch_flash()
        |> put_flash(:info, "You were signed out after a period of inactivity.")
        |> redirect(to: LagrangeWeb.Auth.Door.path(conn, "sign-in"))
        |> halt()
    end
  end

  defp remember_path(%{method: "GET"} = conn),
    do: put_session(conn, :return_to, Phoenix.Controller.current_path(conn))

  defp remember_path(conn), do: conn

  defp unbind(conn, user, tenant_id, reason) do
    message =
      (reason == :refused_by_product && Binding.refusal_message(user, tenant_id)) ||
        refusal_message(reason)

    conn
    |> LagrangeWeb.TenantSession.unbind(reason)
    |> Phoenix.Controller.fetch_flash()
    |> put_flash(:error, message)
    |> redirect(to: "/organizations")
    |> halt()
  end

  defp refusal_message(state)
       when state in [:tenant_provisioning, :tenant_suspended, :tenant_offboarding],
       do: LagrangeWeb.Plugs.LoadScope.refusal_message(state)

  defp refusal_message(:not_bound), do: gettext("No organization was named.")

  defp refusal_message(:refused_by_product),
    do: gettext("This organization is not admitting you at the moment.")

  defp refusal_message(:password_change_required),
    do: gettext("This organization asks you to set a new password before you continue.")

  defp refusal_message(_other), do: gettext("That organization is not available to you.")

  defp refuse(conn, reason) do
    conn
    |> put_resp_header("x-lagrange-binding-error", to_string(reason))
    |> send_resp(403, "You are not a member of this organization.")
    |> halt()
  end
end
