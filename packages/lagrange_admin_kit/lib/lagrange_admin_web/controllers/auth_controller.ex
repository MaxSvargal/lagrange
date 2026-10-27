defmodule LagrangeAdminWeb.AuthController do
  @moduledoc """
  Where the operator's password and passkey strategies land
  (`/auth/operator/password/sign_in`, `/auth/operator/passkey/sign_in`), and
  sign-out. The passkey hook posts with `fetch`, so it is answered in JSON.

  Sign-in renews the session, starts the idle clock and drops any stored
  step-up. Every refusal reads the same, whatever was wrong. Sign-out revokes
  the token before dropping the session.
  """
  @moduledoc tier: :internal
  use LagrangeAdminWeb, :controller
  use AshAuthentication.Phoenix.Controller

  alias LagrangeAdminWeb.OperatorAuth
  alias LagrangeAdminWeb.Plugs.IdleTimeout

  @impl true
  def success(conn, {:passkey, :sign_in}, operator, _token) do
    conn
    |> sign_in(operator)
    |> json(%{redirect: ~p"/"})
  end

  def success(conn, _activity, operator, _token) do
    conn
    |> sign_in(operator)
    |> redirect(to: ~p"/")
  end

  defp sign_in(conn, operator) do
    conn
    |> store_in_session(operator)
    |> put_session(IdleTimeout.session_key(), IdleTimeout.now())
    # A step-up belongs to whoever confirmed it; sign-in starts with none.
    |> delete_session(LagrangeAdminWeb.StepUp.session_key())
    |> assign(:current_user, operator)
  end

  @impl true
  def failure(conn, {:passkey, :sign_in}, _reason) do
    conn
    |> put_status(:unauthorized)
    |> json(%{error: "That passkey did not sign you in."})
  end

  def failure(conn, _activity, _reason) do
    conn
    |> put_flash(:error, "That email, password and code did not sign you in.")
    |> redirect(to: ~p"/sign-in")
  end

  @impl true
  def sign_out(conn, _params) do
    conn
    |> OperatorAuth.sign_out()
    |> put_flash(:info, "You are signed out.")
    |> redirect(to: ~p"/sign-in")
  end
end
