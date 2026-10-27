defmodule LagrangeAdminWeb.Plugs.IdleTimeout do
  @moduledoc """
  The 3-day idle bound on an admin session, inside the operator token's
  one-month lifetime.

  The session keeps `"last_active_at"` (unix seconds, server clock), written
  at sign-in and on every passing request. An idle session, or one without
  the key, has its token revoked and is sent to sign-in. Runs after
  `OperatorAuth, :fetch_operator`; live sockets use the `:check_idle` hook.
  """
  @moduledoc tier: :internal
  import Plug.Conn
  import Phoenix.Controller, only: [redirect: 2, put_flash: 3]

  alias LagrangeAdminWeb.OperatorAuth
  alias Lagrange.Operators.Operator

  @key "last_active_at"

  @doc "The session key the last activity lives under."
  def session_key, do: @key

  @doc """
  The idle bound, in seconds: 3 days. The product app's `#{inspect(__MODULE__)}` config
  takes `idle_seconds` and `tick_ms`, for tests of the live timer only.
  """
  def idle_seconds, do: setting(:idle_seconds, 3 * 24 * 60 * 60)

  defp tick_ms, do: setting(:tick_ms, 60_000)

  defp setting(key, default),
    do: LagrangeAdminWeb.endpoint().otp_app() |> Lagrange.Config.get_env(__MODULE__, []) |> Keyword.get(key, default)

  @doc "Now, as the session stores it."
  def now, do: System.os_time(:second)

  @doc "True when `last_active_at` is missing or more than 3 days before `now`."
  @spec idle?(integer() | nil, integer()) :: boolean()
  def idle?(last_active_at, now \\ now())

  def idle?(last_active_at, now) when is_integer(last_active_at),
    do: now - last_active_at > idle_seconds()

  def idle?(_missing, _now), do: true

  def init(opts), do: opts

  def call(%{assigns: %{current_user: %Operator{}}} = conn, _opts) do
    if idle?(get_session(conn, @key)) do
      conn
      |> OperatorAuth.sign_out()
      |> put_flash(:info, "Your session ended after 3 days of inactivity. Sign in again.")
      |> redirect(to: OperatorAuth.sign_in_path())
      |> halt()
    else
      put_session(conn, @key, now())
    end
  end

  def call(conn, _opts), do: conn

  @doc """
  `on_mount :check_idle`. The socket's clock moves with each operator event;
  a tick every minute signs an idle socket out. A tick after activity asks
  the browser to `POST /session/touch` so the cookie stays fresh for a
  reconnect.
  """
  def on_mount(:check_idle, _params, session, socket) do
    last = session[@key]

    if idle?(last) do
      OperatorAuth.revoke_token(session[OperatorAuth.session_key()])
      {:halt, Phoenix.LiveView.redirect(socket, to: OperatorAuth.sign_in_path())}
    else
      if Phoenix.LiveView.connected?(socket), do: schedule_tick()

      socket =
        socket
        |> Phoenix.Component.assign(:idle_since, last)
        |> Phoenix.Component.assign(:idle_touched, last)
        |> Phoenix.Component.assign(:idle_token, session[OperatorAuth.session_key()])
        |> Phoenix.LiveView.attach_hook(:idle_activity, :handle_event, &touch/3)
        |> Phoenix.LiveView.attach_hook(:idle_tick, :handle_info, &tick/2)

      {:cont, socket}
    end
  end

  defp touch(_event, _params, socket),
    do: {:cont, Phoenix.Component.assign(socket, :idle_since, now())}

  defp tick(:check_idle, socket) do
    if idle?(socket.assigns.idle_since) do
      OperatorAuth.revoke_token(socket.assigns.idle_token)
      {:halt, Phoenix.LiveView.redirect(socket, to: OperatorAuth.sign_in_path())}
    else
      schedule_tick()
      {:halt, touch_cookie(socket)}
    end
  end

  defp tick(_message, socket), do: {:cont, socket}

  defp touch_cookie(%{assigns: %{idle_since: since, idle_touched: touched}} = socket)
       when since > touched do
    socket
    |> Phoenix.Component.assign(:idle_touched, since)
    |> Phoenix.LiveView.push_event("admin:touch-session", %{})
  end

  defp touch_cookie(socket), do: socket

  defp schedule_tick, do: Process.send_after(self(), :check_idle, tick_ms())
end
