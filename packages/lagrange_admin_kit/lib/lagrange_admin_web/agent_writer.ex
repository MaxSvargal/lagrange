defmodule LagrangeAdminWeb.AgentWriter do
  @moduledoc """
  The agent-configuration screens' write guard (`admin-console/FR-023`):
  assigns `writer?` from the operator's `configures_agents?` and, for an
  operator without it, refuses the page's write events with a flash.

      on_mount {LagrangeAdminWeb.AgentWriter, :guard}
      on_mount {LagrangeAdminWeb.AgentWriter, {:guard, only: ~w(publish), refusal: "..."}}

  `:guard` refuses every event but `"cancel"`; `only:` refuses just the
  events named.
  """
  @moduledoc tier: :internal
  import Phoenix.Component, only: [assign: 3]
  import Phoenix.LiveView, only: [attach_hook: 4, put_flash: 3]

  @refusal "Only an operator who configures agents may change them."

  def on_mount(:guard, params, session, socket),
    do: on_mount({:guard, []}, params, session, socket)

  def on_mount({:guard, opts}, _params, _session, socket) do
    writer? = socket.assigns.current_user.configures_agents? == true
    refusal = Keyword.get(opts, :refusal, @refusal)
    refused? = refuses(Keyword.get(opts, :only))

    socket =
      socket
      |> assign(:writer?, writer?)
      |> attach_hook(:agent_writer, :handle_event, fn event, _params, socket ->
        if socket.assigns.writer? or not refused?.(event),
          do: {:cont, socket},
          else: {:halt, put_flash(socket, :error, refusal)}
      end)

    {:cont, socket}
  end

  defp refuses(nil), do: &(&1 != "cancel")
  defp refuses(only), do: &(&1 in only)
end
