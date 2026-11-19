defmodule LagrangeConsoleWeb.OperatorAuth do
  @moduledoc """
  Who may open the console (`monitoring-console/FR-007`): the session's actor,
  an operator by its `"operator_token"` or a user by its `"user_token"`, must
  match `Lagrange.Resource.Checks.ActorIsOperator`. No one signed in is sent
  to sign-in; anyone else gets 403.
  """
  import Plug.Conn
  import Phoenix.Controller, only: [redirect: 2]

  alias AshAuthentication.Plug.Helpers
  alias Lagrange.Resource.Checks.ActorIsOperator

  @operator_key "operator_token"
  @sign_in "/sign-in"

  def operator_key, do: @operator_key

  @spec actor(map()) :: struct() | nil
  def actor(session) do
    with :error <- from(Lagrange.Operators.Operator, session),
         :error <- from(Lagrange.Accounts.User, session) do
      nil
    else
      {:ok, actor} -> actor
    end
  end

  @spec operator?(struct() | nil) :: boolean()
  def operator?(nil), do: false
  def operator?(actor), do: ActorIsOperator.match?(actor, %{}, [])

  defp from(resource, session),
    do: Helpers.authenticate_resource_from_session(resource, session, :lagrange_kernel, [])

  def init(action) when action in [:fetch_actor, :require_operator], do: action

  def call(conn, :fetch_actor), do: assign(conn, :current_user, actor(get_session(conn)))

  def call(%{assigns: %{current_user: nil}} = conn, :require_operator),
    do: conn |> redirect(to: @sign_in) |> halt()

  def call(%{assigns: %{current_user: actor}} = conn, :require_operator) do
    if operator?(actor),
      do: conn,
      else: conn |> put_resp_content_type("text/plain") |> send_resp(403, "Forbidden") |> halt()
  end

  def on_mount(:require_operator, _params, session, socket) do
    actor = actor(session)

    cond do
      operator?(actor) ->
        {:cont, Phoenix.Component.assign(socket, :current_user, actor)}

      is_nil(actor) ->
        {:halt, Phoenix.LiveView.redirect(socket, to: @sign_in)}

      true ->
        {:halt, Phoenix.LiveView.redirect(socket, to: "/sign-out")}
    end
  end
end
