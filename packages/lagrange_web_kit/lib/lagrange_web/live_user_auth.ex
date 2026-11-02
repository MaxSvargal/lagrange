defmodule LagrangeWeb.LiveUserAuth do
  @moduledoc """
  `on_mount` hooks that put the signed-in user on a LiveView.

  ⚠️ This hook establishes the **actor**; `LagrangeWeb.Live.ScopeHook` establishes
  the **tenant**. They compose in that order — user first, scope second.

  `:current_user` loads the user: the connected mount verifies the session's
  token through `AshAuthentication.Phoenix.LiveSession.on_mount/4`, and the
  dead render takes the `current_user` that `:load_from_session` verified on
  the same request. It runs first, after `{LiveSession, {:set_otp_app, _}}`;
  `:live_user_required` runs next and refuses a missing user.

  The order is fixed: `ScopeHook` first would hand an unauthenticated visitor
  a suspended-tenant refusal that discloses the organization's state.
  """
  @moduledoc tier: :internal, facade: LagrangeWeb.Shell.Hooks

  import Phoenix.Component
  use LagrangeWeb, :verified_routes

  def on_mount(:current_user, params, session, socket) do
    if Phoenix.LiveView.connected?(socket) do
      AshAuthentication.Phoenix.LiveSession.on_mount(:default, params, session, socket)
    else
      {:cont, assign_new(socket, :current_user, fn -> nil end)}
    end
  end

  def on_mount(:live_user_optional, _params, _session, socket) do
    if socket.assigns[:current_user] do
      {:cont, socket}
    else
      {:cont, assign(socket, :current_user, nil)}
    end
  end

  def on_mount(:live_user_required, _params, _session, socket) do
    if user = socket.assigns[:current_user] do
      # Locking a person's sign-in revokes their tokens and then says so on this
      # topic.
      {:cont,
       LagrangeWebKit.LiveAuth.revocable(socket,
         pubsub: Lagrange.Platform.Config.pubsub(),
         topic: Lagrange.Accounts.socket_topic(user.id),
         to: LagrangeWeb.Auth.Door.path(socket, "sign-in")
       )}
    else
      # A refusal is an event, not an absence (FR-061). Without this
      # the only trace of somebody being turned away from a tenant-scoped
      # surface is a redirect, which looks exactly like a person choosing to
      # visit `/sign-in`.
      #
      # `socket.view` rather than the path: the path is a parameter of the
      # request and a high-cardinality one, while the LiveView module names the
      # surface that did the refusing.
      Lagrange.Accounts.Telemetry.access_refused(socket.view, :no_authenticated_user)

      {:halt,
       Phoenix.LiveView.redirect(socket, to: LagrangeWeb.Auth.Door.path(socket, "sign-in"))}
    end
  end

  def on_mount(:live_no_user, _params, _session, socket) do
    if socket.assigns[:current_user] do
      {:halt, Phoenix.LiveView.redirect(socket, to: ~p"/")}
    else
      {:cont, assign(socket, :current_user, nil)}
    end
  end
end
