defmodule LagrangeConsoleWeb.SessionController do
  @moduledoc "The operator's sign-in with password and second factor (`operators/FR-006`)."
  use LagrangeConsoleWeb, :controller

  alias LagrangeConsoleWeb.OperatorAuth

  def new(conn, _params), do: render(conn, :new, error: nil)

  def create(conn, %{"operator" => params}) do
    Lagrange.Operators.Operator
    |> Ash.Query.for_read(:sign_in_with_password, Map.take(params, ~w(email password totp_code)),
      context: %{private: %{ash_authentication?: true}}
    )
    |> Ash.read_one()
    |> case do
      {:ok, %{__metadata__: %{token: token}}} ->
        conn
        |> configure_session(renew: true)
        |> put_session(OperatorAuth.operator_key(), token)
        |> redirect(to: ~p"/machines")

      _refused ->
        conn |> put_status(401) |> render(:new, error: "Sign-in failed.")
    end
  end

  def create(conn, _params), do: conn |> put_status(401) |> render(:new, error: "Sign-in failed.")

  def delete(conn, _params),
    do: conn |> configure_session(drop: true) |> redirect(to: ~p"/sign-in")
end
