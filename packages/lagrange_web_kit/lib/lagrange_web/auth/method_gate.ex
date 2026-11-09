defmodule LagrangeWeb.Auth.MethodGate do
  @moduledoc """
  Answers a sign-in method's routes as an unknown path when the product
  does not list the method, and the registration page when registration is
  by invitation only (`accounts/FR-059`). The actions behind the routes
  refuse on their own; this keeps the routes from saying the method exists.
  """
  @moduledoc tier: :internal, facade: "LagrangeWeb.Shell.Router"

  alias Lagrange.Accounts.SignIn

  def init(opts), do: opts

  def call(conn, _opts) do
    if open?(conn.path_info),
      do: conn,
      else: raise(Phoenix.Router.NoRouteError, conn: conn, router: conn.private[:phoenix_router])
  end

  defp open?(["auth", "user", "passkey" | _rest]), do: SignIn.method?(:passkey)
  defp open?(["auth", "user", "password" | _rest]), do: SignIn.method?(:password)
  defp open?(["reset" | _rest]), do: SignIn.method?(:password)
  defp open?(["password-reset" | _rest]), do: SignIn.method?(:password)
  defp open?(["register"]), do: SignIn.method?(:password) and SignIn.open_registration?()
  defp open?(_path), do: true
end
