defmodule MyAppWeb.InvitationController do
  use MyAppWeb, :controller

  alias MyApp.Accounts.Teams

  def show(conn, %{"token" => token}) do
    case {Teams.invitation(token), conn.assigns.who} do
      {{:ok, invitation}, %{user: %{}}} ->
        render(conn, :show, state: :join, invitation: invitation, token: token)

      {{:ok, invitation}, _visitor} ->
        conn
        |> put_session(:invitation, token)
        |> render(:show, state: :open, invitation: invitation, token: token)

      {{:error, state}, _who} ->
        render(conn, :show, state: state, invitation: nil, token: token)
    end
  end

  def accept(conn, %{"token" => token} = params) do
    with %{user: %{} = user} <- conn.assigns.who,
         {:ok, membership} <- Teams.accept(token, user) do
      conn |> put_session(:organization_id, membership.organization_id) |> redirect(to: "/")
    else
      {:error, state} when state in [:expired, :used] ->
        render(conn, :show, state: state, invitation: nil, token: token)

      {:error, _error} ->
        render(conn, :show, state: :invalid, invitation: nil, token: token)

      _visitor ->
        show(conn, params)
    end
  end
end
