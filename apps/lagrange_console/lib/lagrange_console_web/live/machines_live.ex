defmodule LagrangeConsoleWeb.MachinesLive do
  @moduledoc "Machines: every source the platform enrolled (`monitoring-console/FR-001`, `FR-007`)."
  use LagrangeConsoleWeb, :live_view

  @impl Phoenix.LiveView
  def mount(_params, _session, socket) do
    sources = Lagrange.Observability.list_sources!(actor: socket.assigns.current_user)
    {:ok, assign(socket, sources: Enum.sort_by(sources, & &1.name), now: DateTime.utc_now())}
  end

  @impl Phoenix.LiveView
  def render(assigns) do
    ~H"""
    <main class="machines">
      <h1>Machines</h1>
      <ul id="sources">
        <li :for={source <- @sources} id={"source-#{source.id}"} class="source">
          <span class="name">{source.name}</span>
          <span class="kind">{source.kind}</span>
          <span class="status">{Lagrange.Observability.source_status(source, @now)}</span>
        </li>
      </ul>
    </main>
    """
  end
end
