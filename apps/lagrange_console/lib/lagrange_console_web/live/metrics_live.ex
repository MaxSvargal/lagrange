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

  defp hint("cpu"),
    do: gettext("How busy the server's processor is; near 100 % for long means work queues up.")

  defp hint("cores"), do: gettext("How many tasks the processor can run at the same time.")

  defp hint("load"),
    do: gettext("How many tasks wanted the processor at once, averaged over a minute.")

  defp hint("memory"),
    do:
      gettext(
        "How much of the server's memory is in use; when it runs out, work slows down or stops."
      )

  defp hint("disk"), do: gettext("How much disk space is taken.")
  defp hint("disk-size"), do: gettext("How large each disk is.")
  defp hint("network"), do: gettext("How much data the server sends and receives each second.")
  defp hint("task-runs"), do: gettext("Each piece of work an AI assistant does on a task.")
  defp hint("gate-runs"), do: gettext("Each quality check, while it runs and with its result.")
  defp hint("agent-runs"), do: gettext("Each piece of work of a helper AI assistant.")
  defp hint("seat-runs"), do: gettext("Each large check on the server kept for them.")

  defp hint("slots"),
    do: gettext("How many workplaces each project has for work side by side.")

  defp hint("gate-steps"), do: gettext("Each stage of a quality check with its result and time.")

  defp hint("gate-verdicts"),
    do: gettext("Each quality check, while it runs and with its result.")

  defp hint("step-flakes"), do: gettext("Stages that failed once and passed when repeated.")

  defp hint("seat-medians"),
    do: gettext("The usual length of each large check, used for forecasts.")

  defp hint("land-queue"), do: gettext("Changes waiting to join the main version.")
  defp hint("deploys"), do: gettext("Each release of a new version.")
  defp hint("holds"), do: gettext("Pauses that stop work on an improvement.")
  defp hint("asks"), do: gettext("Questions that wait for an answer.")
  defp hint("items"), do: gettext("Points that wait for a decision.")

  defp hint("turns"),
    do: gettext("Each step of an AI assistant, with its volume of work and cost.")

  defp hint("outcomes"), do: gettext("How each task ended.")
  defp hint("limits"), do: gettext("How much of each subscription's limit is used.")
  defp hint("changes"), do: gettext("Each planned improvement and its state.")

  defp hint("run-queue"),
    do:
      gettext(
        "Work waiting inside the platform for its turn; a growing queue means the platform falls behind."
      )

  defp hint(_id), do: ""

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
      <:lead>
        {gettext(
          "Every figure the platform can record, where it comes from and when it was last recorded. A figure marked as not collected is planned but not gathered yet; that is not an error."
        )}
      </:lead>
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
                <tr :for={f <- figures} data-figure={f.id} title={hint(f.id)}>
                  <td>
                    {name(f.id, f.name)}
                    <p class="hint">{hint(f.id)}</p>
                  </td>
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
