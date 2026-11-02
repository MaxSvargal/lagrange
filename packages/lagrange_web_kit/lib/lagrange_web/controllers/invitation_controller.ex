defmodule LagrangeWeb.InvitationController do
  @moduledoc """
  The page an invitation's link opens, and its acceptance (`accounts/FR-023/S1`).

  A signed-out visitor is sent to sign in and brought back. Only the invited
  address may read the invitation, so anyone else is told it is not available
  to them. Acceptance binds this session to the organization and lands on the
  product's declared home.
  """
  @moduledoc tier: :public
  use LagrangeWeb, :controller

  alias Lagrange.Accounts
  alias Lagrange.Accounts.Binding
  alias Lagrange.Accounts.Invitation
  alias Lagrange.Product.Declaration

  def show(conn, %{"id" => id}) do
    with_invitation(conn, id, fn conn, invitation ->
      render_invitation(conn, invitation, state(invitation))
    end)
  end

  def accept(conn, %{"id" => id}) do
    with_invitation(conn, id, fn conn, invitation ->
      user = conn.assigns.current_user

      case Accounts.accept_invitation(invitation, actor: user) do
        {:ok, accepted} ->
          enter(conn, user, accepted.tenant_id)

        {:error, error} ->
          state = Invitation.refusal(error) || :failed

          conn
          |> put_status(status_for(state))
          |> render_invitation(invitation, state)
      end
    end)
  end

  defp with_invitation(%{assigns: %{current_user: %{} = user}} = conn, id, fun) do
    with {:ok, id} <- Ecto.UUID.cast(id),
         {:ok, invitation} <- Accounts.get_invitation(id, actor: user) do
      fun.(conn, invitation)
    else
      _absent ->
        conn
        |> put_status(404)
        |> render(:unavailable, email: to_string(user.email))
    end
  end

  defp with_invitation(conn, id, _fun), do: sign_in_first(conn, id)

  defp sign_in_first(conn, id) do
    conn
    |> put_session(:return_to, "/invitations/#{URI.encode(id)}")
    |> redirect(to: LagrangeWeb.Auth.Door.path(conn, "sign-in"))
  end

  defp render_invitation(conn, invitation, state) do
    summary = Accounts.invitation_summary(invitation)

    render(conn, :show,
      invitation: invitation,
      organization: summary.organization,
      inviter: summary.inviter,
      state: state
    )
  end

  defp state(%Invitation{accepted_at: at}) when not is_nil(at), do: :already_accepted
  defp state(%Invitation{superseded_by_id: id}) when not is_nil(id), do: :superseded

  defp state(%Invitation{expires_at: expires_at}) do
    if DateTime.compare(expires_at, DateTime.utc_now()) == :gt, do: :pending, else: :expired
  end

  defp enter(conn, user, tenant_id) do
    case Binding.bind(user, tenant_id) do
      {:ok, _scope} ->
        conn
        |> LagrangeWeb.TenantSession.bind(tenant_id)
        |> redirect(to: Declaration.identity().home)

      {:error, _reason} ->
        redirect(conn, to: ~p"/organizations")
    end
  end

  defp status_for(:already_accepted), do: 409
  defp status_for(:superseded), do: 410
  defp status_for(:expired), do: 410
  defp status_for(:failed), do: 500
  defp status_for(_tenant_state), do: 422
end
