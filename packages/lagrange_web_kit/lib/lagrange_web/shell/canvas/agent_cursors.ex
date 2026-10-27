defmodule LagrangeWeb.Shell.Canvas.AgentCursors do
  @moduledoc """
  The layer of agent cursors on the canvas surface (`studio/FR-294`,
  `studio/FR-295`). Which lanes are working, where the coder is and what the
  lanes are called come from the product.
  """
  use Phoenix.Component

  alias LagrangeWeb.Shell.Canvas.AgentPresence
  alias LagrangeWeb.Shell.Canvas.Presenter
  alias Phoenix.LiveView.JS

  attr :items, :list, required: true
  attr :working, :list, required: true, doc: "the variant ids whose lanes are working"
  attr :coder_target, :string, default: nil, doc: "the id of the card the coder is on"
  attr :names, :list, required: true, doc: "the lanes' names, in slot order"

  def agent_cursors(assigns) do
    assigns = assign(assigns, :agents, agents(assigns))

    ~H"""
    <div
      id="studio-canvas-agents"
      data-part="canvas-agents"
      phx-hook=".AgentCursors"
      aria-hidden="true"
      class="pointer-events-none absolute left-0 top-0"
    >
      <div
        :for={agent <- @agents}
        id={"agent-cursor-" <> agent.key}
        data-part="agent-cursor"
        data-agent-key={agent.key}
        data-agent-role={agent.role}
        data-agent-name={agent.name}
        data-tone={agent.tone}
        data-target={agent.target_item_id}
        data-state="active"
        class="ax-agent-cursor"
        style={card_focus(@items, agent.target_item_id)}
        phx-mounted={JS.ignore_attributes(["style", "data-focus-*"])}
        phx-remove={
          JS.set_attribute({"data-state", "leaving"})
          |> JS.transition({"ax-agent-leave", "ax-agent-leave-from", "ax-agent-leave-to"},
            time: 400
          )
        }
      >
        <div
          class="ax-agent-cursor-scale"
          style={"--agent-drift-x: #{agent.drift.x}; --agent-drift-y: #{agent.drift.y}; --agent-drift-phase: #{agent.drift.phase}"}
        >
          <div class="ax-agent-cursor-drift-x">
            <div class="ax-agent-cursor-drift-y">
              <div class="ax-agent-cursor-body">
                <span class="ax-agent-cursor-arrow"></span>
                <span class="ax-agent-cursor-label" data-part="agent-cursor-label">{agent.name}</span>
              </div>
            </div>
          </div>
        </div>
      </div>
    </div>
    <script :type={Phoenix.LiveView.ColocatedHook} name=".AgentCursors">
      import hook from "@/js/studio/canvas/agent_cursors.js";
      export default hook;
    </script>
    """
  end

  defp agents(assigns),
    do: AgentPresence.derive(assigns.items, assigns.working, assigns.coder_target, assigns.names)

  defp card_focus(items, item_id) do
    case Enum.find(items, &(&1.id == item_id)) do
      %{position: %{x: x, y: y, width: width}} ->
        "--agent-focus-x: #{round(x + width / 2)}px; --agent-focus-y: #{round(y + Presenter.window_height() / 3)}px"

      nil ->
        nil
    end
  end
end
