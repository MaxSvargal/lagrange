defmodule LagrangeAdminWeb.OperatorAuth do
  @moduledoc """
  Who is signed in to the admin app: an `Lagrange.Operators.Operator`, read from
  the admin session's `"operator_token"` only, assigned as `:current_user`.
  `retrieve_from_session/3` is avoided because it would honour a customer token.

  Plugs `:fetch_operator` and `:require_operator`; LiveView hook
  `on_mount {LagrangeAdminWeb.OperatorAuth, :require_operator}`. A live page
  re-reads the operator's token and row on every event and every `tick_ms`
  (`operators/FR-017`), so a disable made by another node ends it; the
  `Lagrange.Operators.socket_topic/1` message only makes that quicker on the
  node that heard it.
  """
  @moduledoc tier: :internal
  import Plug.Conn
  import Phoenix.Controller, only: [redirect: 2]

  require Logger

  alias AshAuthentication.Plug.Helpers
  alias AshAuthentication.TokenResource
  alias Lagrange.Operators.Operator

  @session_key "operator_token"
  @sign_in "/sign-in"
  @tick :check_operator_standing

  @doc "The session key the operator's token lives under."
  def session_key, do: @session_key

  @doc "The sign-in path every refusal is sent to."
  def sign_in_path, do: @sign_in

  @doc "The operator a session map authenticates, or `:error`."
  @spec operator_from_session(map()) :: {:ok, Operator.t()} | :error
  def operator_from_session(session) when is_map(session) do
    Helpers.authenticate_resource_from_session(Operator, session, :lagrange_platform, [])
  end

  @doc """
  Revokes the session's operator token, if any. A token that cannot be
  revoked (malformed, already gone) is logged: the session is dropped anyway,
  and the token dies at its one-month bound.
  """
  @spec revoke_token(String.t() | nil) :: :ok
  def revoke_token(token) when is_binary(token) do
    case TokenResource.Actions.revoke(Lagrange.Operators.Token, token, []) do
      :ok ->
        :ok

      error ->
        Logger.warning("admin sign-out: the operator token was not revoked: #{inspect(error)}")
        :ok
    end
  end

  def revoke_token(_none), do: :ok

  @doc "Revokes the operator token and drops the whole session (sign-out, idle)."
  @spec sign_out(Plug.Conn.t()) :: Plug.Conn.t()
  def sign_out(conn) do
    conn |> get_session(@session_key) |> revoke_token()
    conn |> configure_session(drop: true) |> assign(:current_user, nil)
  end

  # --- plugs ---

  def init(action) when action in [:fetch_operator, :require_operator], do: action

  def call(conn, :fetch_operator) do
    case operator_from_session(get_session(conn)) do
      {:ok, operator} ->
        assign(conn, :current_user, operator)

      # A step-up outlives no token it was confirmed under.
      :error ->
        conn
        |> delete_session(@session_key)
        |> delete_session(LagrangeAdminWeb.StepUp.session_key())
        |> assign(:current_user, nil)
    end
  end

  def call(%{assigns: %{current_user: %Operator{}}} = conn, :require_operator), do: conn

  def call(conn, :require_operator) do
    conn |> redirect(to: @sign_in) |> halt()
  end

  # --- LiveView ---

  def on_mount(:require_operator, _params, session, socket) do
    case operator_from_session(session) do
      {:ok, operator} ->
        if Phoenix.LiveView.connected?(socket), do: schedule_tick()

        socket =
          socket
          |> Phoenix.Component.assign(
            :current_user,
            LagrangeAdminWeb.StepUp.restore(operator, session)
          )
          |> Phoenix.Component.assign(:operator_session, Map.take(session, [@session_key]))
          # Broadcast by `Lagrange.Operators.Changes.RevokeAccess` once tokens are revoked.
          |> LagrangeWebKit.LiveAuth.revocable(
            pubsub: Lagrange.Platform.Config.pubsub(),
            topic: Lagrange.Operators.socket_topic(operator.id),
            to: @sign_in
          )
          |> Phoenix.LiveView.attach_hook(:operator_tick, :handle_info, &on_info/2)
          |> Phoenix.LiveView.attach_hook(:operator_standing, :handle_event, &standing/3)

        {:cont, socket}

      :error ->
        {:halt, Phoenix.LiveView.redirect(socket, to: @sign_in)}
    end
  end

  defp on_info(@tick, socket) do
    case operator_from_session(socket.assigns.operator_session) do
      {:ok, _operator} ->
        schedule_tick()
        {:halt, socket}

      :error ->
        {:halt, Phoenix.LiveView.redirect(socket, to: @sign_in)}
    end
  end

  defp on_info(_message, socket), do: {:cont, socket}

  defp standing(_event, _params, socket) do
    case operator_from_session(socket.assigns.operator_session) do
      {:ok, _operator} -> {:cont, socket}
      :error -> {:halt, Phoenix.LiveView.redirect(socket, to: @sign_in)}
    end
  end

  defp schedule_tick do
    interval =
      LagrangeAdminWeb.endpoint().otp_app() |> Lagrange.Config.get_env(__MODULE__, []) |> Keyword.get(:tick_ms, 15_000)

    Process.send_after(self(), @tick, interval)
  end
end
