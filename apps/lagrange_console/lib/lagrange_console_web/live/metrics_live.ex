defmodule LagrangeConsoleWeb.MetricsLive do
  @moduledoc """
  Metrics (`monitoring-console/FR-009`): every figure the platform knows how
  to record, by area, with its source, last record and record count in the
  chosen range, or `not collected`.
  """
  use LagrangeConsoleWeb, :live_view

  alias LagrangeConsole.{Catalog, Reads, Work}
  alias LagrangeConsoleWeb.{LivePage, Parts}

  @impl Phoenix.LiveView
  def mount(_params, _session, socket), do: {:ok, LivePage.watch(socket, [])}

  @impl Phoenix.LiveView
  def handle_params(params, _uri, socket),
    do: {:noreply, socket |> assign(:range, LivePage.range(params)) |> load()}

  @impl Phoenix.LiveView
  def handle_info(message, socket) do
    case LivePage.message(message, socket) do
      {:reload, socket} -> {:noreply, load(socket)}
      {:wait, socket} -> {:noreply, socket}
    end
  end

  defp load(socket) do
    {_name, seconds} = socket.assigns.range
    now = DateTime.utc_now()
    states = Reads.states(Enum.uniq(Catalog.state_kinds() ++ Work.kinds()))

    assign(socket,
      areas: Catalog.figures(Reads.counts(seconds), states, {DateTime.add(now, -seconds), now}),
      projects: Work.projects(states, socket.assigns.seen)
    )
  end

  defp area("machines"), do: pgettext("area", "machines")
  defp area("work"), do: pgettext("area", "work")
  defp area("checks"), do: pgettext("area", "checks")
  defp area("landing"), do: pgettext("area", "landing")
  defp area("deploy"), do: pgettext("area", "deploy")
  defp area("waiting"), do: pgettext("area", "waiting")
  defp area("spend"), do: pgettext("area", "spend")
  defp area("OpenSpec"), do: pgettext("area", "OpenSpec")
  defp area("platform"), do: pgettext("area", "platform")
  defp area(other), do: other

  defp kind(:metric), do: gettext("metric")
  defp kind(:event), do: gettext("event")
  defp kind(:state), do: gettext("state")

  defp source("host agent"), do: gettext("host agent")
  defp source("loop state reporter"), do: gettext("loop state reporter")
  defp source("not reported yet"), do: gettext("not reported yet")
  defp source("gatehouse events"), do: gettext("gatehouse events")
  defp source("loop events"), do: gettext("loop events")
  defp source("node telemetry"), do: gettext("node telemetry")
  defp source(other), do: other

  defp name("cpu", _name), do: gettext("CPU busy")
  defp name("cores", _name), do: gettext("Cores")
  defp name("load", _name), do: gettext("Load average")
  defp name("memory", _name), do: gettext("Memory used")
  defp name("disk", _name), do: gettext("Disk use")
  defp name("disk-size", _name), do: gettext("Disk size")
  defp name("network", _name), do: gettext("Network")
  defp name("task-runs", _name), do: gettext("Task runs")
  defp name("gate-runs", _name), do: gettext("Gate runs")
  defp name("agent-runs", _name), do: gettext("Subagent runs")
  defp name("seat-runs", _name), do: gettext("Heavy-run seat runs")
  defp name("slots", _name), do: gettext("Loop slots")
  defp name("gate-steps", _name), do: gettext("Gate steps")
  defp name("gate-verdicts", _name), do: gettext("Gate runs")
  defp name("step-flakes", _name), do: gettext("Step flakes")
  defp name("seat-medians", _name), do: gettext("Seat medians")
  defp name("land-queue", _name), do: gettext("Land queue")
  defp name("deploys", _name), do: gettext("Deploys")
  defp name("holds", _name), do: gettext("Holds")
  defp name("asks", _name), do: gettext("Asks")
  defp name("items", _name), do: gettext("Items")
  defp name("turns", _name), do: gettext("Agent turns")
  defp name("outcomes", _name), do: gettext("Task outcomes")
  defp name("limits", _name), do: gettext("Account limits")
  defp name("changes", _name), do: gettext("Changes")
  defp name("run-queue", _name), do: gettext("BEAM run queue")
  defp name(_id, name), do: name

  @impl Phoenix.LiveView
  def render(assigns) do
    ~H"""
    <Layouts.app
      locale={@locale}
      address={@locale_address}
      page="Metrics"
      path="/metrics"
      project={@project}
      projects={@projects}
    >
      <div class="filters">
        <label>{gettext("Range")}</label>
        <Parts.ranges path="/metrics" range={elem(@range, 0)} ranges={LivePage.ranges()} />
      </div>
      <div class="panel" id="catalog">
        <div class="ph">
          <h2>{gettext("What the platform records")}</h2><span class="sub">
            {gettext("each figure's source, last record and records in the range")}
          </span>
        </div>
        <div class="tbl">
          <table class="t">
            <thead>
              <tr>
                <th>{gettext("Figure")}</th>
                <th>{gettext("Recorded as")}</th>
                <th>{gettext("Source")}</th>
                <th class="num">{gettext("Last record")}</th>
                <th class="num">{gettext("Records")}</th>
              </tr>
            </thead>
            <tbody>
              <%= for {area, figures} <- @areas do %>
                <tr class="grp">
                  <td colspan="5">{area(area)}</td>
                </tr>
                <tr :for={f <- figures} data-figure={f.id}>
                  <td>{name(f.id, f.name)}</td>
                  <td>{kind(f.kind)} <code>{f.key}</code></td>
                  <td class="muted">{source(f.source)}</td>
                  <%= if f.found do %>
                    <td class="num last">{Format.day(f.found.last)}</td>
                    <td class="num count">{f.found.count}</td>
                  <% else %>
                    <td class="num" colspan="2"><Parts.miss /></td>
                  <% end %>
                </tr>
              <% end %>
            </tbody>
          </table>
        </div>
      </div>
    </Layouts.app>
    """
  end
end
