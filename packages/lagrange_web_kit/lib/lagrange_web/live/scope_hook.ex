defmodule LagrangeWeb.Live.ScopeHook do
  @moduledoc """
  Establishes tenant scope for a LiveView, at mount and on every reconnect.

  The connected mount rebuilds the scope from the session, so a tenant
  suspended while the socket was disconnected is not resumed from memory. The
  dead render takes the scope `LagrangeWeb.Plugs.LoadScope` built on the same
  request. The hook also
  subscribes to the tenant's topic, so a suspension while connected reaches
  this session rather than waiting for the next request.
  """
  @moduledoc tier: :internal, facade: LagrangeWeb.Shell.Hooks
  import Phoenix.Component, only: [assign: 3, assign_new: 3]
  import Phoenix.LiveView, only: [attach_hook: 4, redirect: 2]

  alias Lagrange.Accounts.Binding
  alias Lagrange.Scope
  alias Lagrange.Tenancy

  def on_mount(:default, _params, session, socket) do
    # The actor comes only from `socket.assigns.current_user`, set by
    # `LagrangeWeb.LiveUserAuth`; with no user, `Binding` refuses. Without the
    # user argument the scope's actor would silently be `nil`.
    #
    # `Binding.from_session/2` re-checks membership on every connected mount
    # and reconnect, since a reconnect is a socket without a request.
    case binding(socket, session) do
      {:ok, scope} ->
        if Phoenix.LiveView.connected?(socket) do
          Phoenix.PubSub.subscribe(
            Lagrange.Platform.Config.pubsub(),
            Tenancy.topic(Scope.tenant_id(scope))
          )
        end

        socket =
          socket
          |> assign(:scope, scope)
          |> attach_hook(:tenant_state_changed, :handle_info, &handle_tenant_state_change/2)

        {:cont, socket}

      {:error, reason} ->
        {:halt, halt_socket(socket, reason)}
    end
  end

  defp binding(socket, session) do
    user = socket.assigns[:current_user]

    if Phoenix.LiveView.connected?(socket) do
      Binding.from_session(session, user)
    else
      socket
      |> assign_new(:scope, fn -> Binding.from_session(session, user) end)
      |> Map.fetch!(:assigns)
      |> Map.fetch!(:scope)
      |> case do
        %Scope{} = scope -> {:ok, scope}
        {:ok, %Scope{}} = built -> built
        {:error, _reason} = refused -> refused
        _absent -> Binding.from_session(session, user)
      end
    end
  end

  # A tenant leaving `active` stops this session serving its data at once.
  defp handle_tenant_state_change({:tenant_state_changed, _tenant_id, :active}, socket) do
    {:halt, socket}
  end

  defp handle_tenant_state_change({:tenant_state_changed, _tenant_id, state}, socket) do
    {:halt, halt_socket(socket, state_reason(state))}
  end

  defp handle_tenant_state_change(_message, socket), do: {:cont, socket}

  defp state_reason(:suspended), do: :tenant_suspended
  defp state_reason(:offboarding), do: :tenant_offboarding
  defp state_reason(:provisioning), do: :tenant_provisioning
  defp state_reason(other), do: other

  defp halt_socket(socket, reason) do
    socket
    |> assign(:scope, nil)
    |> assign(:scope_error, reason)
    |> redirect(to: refusal_destination(reason))
  end

  # A binding refusal goes to the binding surface. A tenant-state refusal goes
  # to `/`: the organization list would likely offer only the one that just
  # refused them.
  defp refusal_destination(reason)
       when reason in [
              :not_a_member,
              :not_bound,
              :no_memberships,
              :refused_by_product,
              :password_change_required
            ],
       do: "/organizations"

  defp refusal_destination(_tenant_state), do: "/"
end
