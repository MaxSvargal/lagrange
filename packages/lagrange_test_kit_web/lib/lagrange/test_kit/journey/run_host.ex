if Mix.env() == :test do
  defmodule LagrangeWeb.Journey.RunHost do
    @moduledoc """
    The page `visit :run` draws: the run's open gate, through the app's
    `gate_pane:` live component. Mounted in isolation with a session scope, or
    routed (test only) with the scope the workspace hooks assign.
    """
    @moduledoc tier: :public
    use Phoenix.LiveView

    @impl true
    def mount(_params, %{"scope" => scope, "gate_id" => gate_id} = session, socket),
      do: {:ok, assign(socket, scope: scope, gate_id: gate_id, decided: nil, pane: pane(session))}

    def mount(%{"gate_id" => gate_id}, session, socket),
      do: {:ok, assign(socket, gate_id: gate_id, decided: nil, pane: pane(session))}

    defp pane(session),
      do: session["gate_pane"] || Keyword.fetch!(LagrangeWeb.Journey.options(), :gate_pane)

    @impl true
    def handle_info({:gate_decided, gate_id}, socket),
      do: {:noreply, assign(socket, :decided, gate_id)}

    @impl true
    def render(assigns) do
      ~H"""
      <p :if={@decided} data-part="decided">{@decided}</p>
      <.live_component
        module={@pane}
        id="gate-pane"
        scope={@scope}
        gate_id={@gate_id}
      />
      """
    end
  end
end
