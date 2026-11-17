defmodule LagrangeWeb.Plugs.LoadScope do
  @moduledoc """
  Builds the tenant scope for a request, before any tenant-scoped work runs.

  It builds a scope but never decides isolation: enforcement lives in the
  resources, so workers and agent runs get the same guarantees from
  `Lagrange.Scope` without this plug.

  When no tenant can be determined, or the tenant is not `active`, the request
  is halted with a status and an `x-lagrange-scope-error` header naming the
  reason.
  """
  @moduledoc tier: :internal, facade: "LagrangeWeb.Shell.Router"
  @behaviour Plug

  import Plug.Conn

  alias Lagrange.Scope

  @impl Plug
  def init(opts), do: opts

  @impl Plug
  def call(conn, _opts) do
    case Scope.from_conn(conn) do
      {:ok, scope} ->
        assign(conn, :scope, scope)

      {:error, reason} ->
        conn
        |> put_status(status_for(reason))
        |> put_resp_header("x-lagrange-scope-error", to_string(reason))
        |> send_resp(status_for(reason), message_for(reason))
        |> halt()
    end
  end

  # Distinguishable outcomes, not a single 403 for everything.
  defp status_for(:tenant_not_determinable), do: 400
  defp status_for(:tenant_not_found), do: 404
  defp status_for(:tenant_provisioning), do: 503
  defp status_for(:tenant_suspended), do: 403
  defp status_for(:tenant_offboarding), do: 410

  defp message_for(:tenant_not_determinable),
    do: "No tenant could be determined for this request."

  defp message_for(:tenant_not_found), do: "Unknown tenant."
  defp message_for(state), do: refusal_message(state)

  @doc "The sentence a member is told about their organization's state, here and on the sign-in and binding pages."
  def refusal_message(:tenant_provisioning), do: "This organization is still being prepared."
  def refusal_message(:tenant_suspended), do: "This organization is suspended."
  def refusal_message(:tenant_offboarding), do: "This organization is being removed."
end
