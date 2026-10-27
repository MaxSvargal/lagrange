defmodule LagrangeWeb.Live.MembershipHook do
  @moduledoc """
  Stops an open session when the membership it rests on is withdrawn.

  Shaped like `LagrangeWeb.Live.ScopeHook`, for the grant rather than tenant
  state, and runs after it. The plugs re-verify membership only on a new
  request or remount; a withdrawal while a socket sits idle reaches the
  session only here.

  The topic is keyed by user. Three outcomes, failing toward refusing:

    * the message names this session's organization: stop,
      `:membership_withdrawn`
    * it names another organization: ignore
    * this session cannot tell (no user, no scope, or a message for a
      different user): stop, `:membership_indeterminate`

  It also owns `:organizations`, the header switcher's list. One subscription
  serves both, since a second one from the same pid delivers every message
  twice. The refresh runs on non-halting paths only, so the halting path
  reads no database. The dead render takes the list
  `LagrangeWeb.Plugs.BindOrganization` put on the conn; the connected mount reads
  it afresh.
  """
  @moduledoc tier: :internal, facade: LagrangeWeb.Shell.Hooks
  import Phoenix.Component, only: [assign: 3, assign_new: 3]
  import Phoenix.LiveView, only: [attach_hook: 4, redirect: 2]

  alias Lagrange.Accounts
  alias Lagrange.Accounts.Binding
  alias Lagrange.Accounts.User
  alias Lagrange.Scope

  def on_mount(:default, _params, _session, socket) do
    case binding_of(socket) do
      {:ok, user_id, _tenant_id} ->
        if Phoenix.LiveView.connected?(socket) do
          Phoenix.PubSub.subscribe(Lagrange.Platform.Config.pubsub(), Accounts.topic(user_id))
        end

        socket =
          socket
          |> mount_organizations()
          |> attach_hook(:membership_changed, :handle_info, &handle_membership/2)

        {:cont, socket}

      :indeterminate ->
        # No user or no scope: nothing to subscribe to or compare against.
        {:halt, halt_socket(socket, :membership_indeterminate)}
    end
  end

  defp handle_membership({:membership_withdrawn, user_id, tenant_id}, socket) do
    case binding_of(socket) do
      # A message for somebody else means this socket is on the wrong topic.
      {:ok, bound_user_id, _tenant_id} when bound_user_id != user_id ->
        {:halt, halt_socket(socket, :membership_indeterminate)}

      {:ok, _user_id, ^tenant_id} ->
        {:halt, halt_socket(socket, :membership_withdrawn)}

      # Bound elsewhere: keep serving, but drop the named organization from
      # the list. Removes by id rather than re-reading, because the message
      # is published before commit and a re-read could race it.
      {:ok, _user_id, _other_tenant_id} ->
        {:cont, forget_organization(socket, tenant_id)}

      :indeterminate ->
        {:halt, halt_socket(socket, :membership_indeterminate)}
    end
  end

  # A grant halts nothing; for this session's user it refreshes the header's
  # list. A grant for somebody else is ignored.
  defp handle_membership({:membership_granted, user_id, _tenant_id}, socket) do
    case binding_of(socket) do
      {:ok, ^user_id, _tenant_id} -> {:cont, assign_organizations(socket)}
      _other -> {:cont, socket}
    end
  end

  defp handle_membership(_message, socket), do: {:cont, socket}

  defp mount_organizations(socket) do
    if Phoenix.LiveView.connected?(socket) do
      assign_organizations(socket)
    else
      assign_new(socket, :organizations, fn ->
        Binding.organizations(socket.assigns[:current_user])
      end)
    end
  end

  # Which organizations this session may act as, for the header. A convenience
  # list, not an enforcement point: `Lagrange.Accounts.Binding.bind/2` decides.
  defp assign_organizations(socket) do
    assign(socket, :organizations, Binding.organizations(socket.assigns[:current_user]))
  end

  # Drops one organization from the assigned list; an absent list stays `[]`.
  defp forget_organization(socket, tenant_id) do
    remaining =
      socket.assigns
      |> Map.get(:organizations, [])
      |> Enum.reject(&(&1.tenant_id == tenant_id))

    assign(socket, :organizations, remaining)
  end

  # What this session is bound to, or `:indeterminate`. Read from the socket's
  # scope, not the database, to keep the halting path free of round trips.
  defp binding_of(socket) do
    with %User{id: user_id} <- socket.assigns[:current_user],
         scope when not is_nil(scope) <- socket.assigns[:scope],
         tenant_id when is_binary(tenant_id) <- Scope.tenant_id(scope) do
      {:ok, user_id, tenant_id}
    else
      _ -> :indeterminate
    end
  end

  # Same shape as `ScopeHook.halt_socket/2`: the scope must be cleared, or the
  # halted socket is one event away from serving with it. Redirects to
  # `/organizations`, since the person may still belong to others.
  defp halt_socket(socket, reason) do
    socket
    |> assign(:scope, nil)
    |> assign(:scope_error, reason)
    |> redirect(to: "/organizations")
  end
end
