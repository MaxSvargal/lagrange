defmodule LagrangeAdminWeb.SessionController do
  @moduledoc """
  The sign-in page, and the idle clock's keep-alive for busy live pages
  (`LagrangeAdminWeb.Plugs.IdleTimeout`).
  """
  @moduledoc tier: :internal
  use LagrangeAdminWeb, :controller

  def new(%{assigns: %{current_user: %Lagrange.Operators.Operator{}}} = conn, _params),
    do: redirect(conn, to: ~p"/")

  def new(conn, _params) do
    render(conn, :new,
      password_auth?:
        Lagrange.Config.get_env(:lagrange_kernel, :operator_password_auth?, false) == true
    )
  end

  # ⚠️ The `:operator` pipeline has already moved `last_active_at`.
  def touch(conn, _params), do: send_resp(conn, 204, "")

  @doc """
  Stores a step-up the live page confirmed. The LiveView cannot write the
  cookie, so it hands the browser a minute-long token naming this operator.
  """
  def step_up(conn, params) do
    case LagrangeAdminWeb.StepUp.verify(conn.assigns.current_user, params["token"]) do
      {:ok, at} ->
        conn |> put_session(LagrangeAdminWeb.StepUp.session_key(), at) |> send_resp(204, "")

      :error ->
        send_resp(conn, 403, "")
    end
  end
end
