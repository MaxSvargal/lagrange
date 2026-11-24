defmodule LagrangeConsoleWeb.MetricsLive do
  @moduledoc """
  Metrics (`monitoring-console/FR-009`, `FR-023`): every figure the platform
  knows how to record, by area, with its writer, last record and record
  count in the chosen range, or why it has none.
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
    actor = socket.assigns.current_user
    {_name, seconds} = socket.assigns.range
    now = DateTime.utc_now()
    from = DateTime.add(now, -seconds)
    states = Reads.states(Enum.uniq(Catalog.state_kinds() ++ Work.kinds()), actor)
    changes = Reads.changes(Catalog.state_kinds(), from, actor)

    assign(socket,
      areas: Catalog.figures(Reads.counts(seconds), states, changes, {from, now}),
      projects: Work.projects(states, socket.assigns.seen)
    )
  end

  @impl Phoenix.LiveView
  def render(assigns) do
    ~H"""
    <Layouts.app page="Metrics" path="/metrics" project={@project} projects={@projects}>
      <div class="filters">
        <label>Range</label>
        <Parts.ranges path="/metrics" range={elem(@range, 0)} ranges={LivePage.ranges()} />
      </div>
      <div class="panel" id="catalog">
        <div class="ph">
          <h2>What the platform records</h2><span class="sub">{gettext(
            "each figure's writer, last record and records in the range"
          )}</span>
        </div>
        <div class="tbl">
          <table class="t">
            <thead>
              <tr>
                <th>Figure</th><th>Recorded as</th><th>{gettext("Writer")}</th><th class="num">
                  Last record
                </th><th class="num">
                  Records
                </th>
              </tr>
            </thead>
            <tbody>
              <%= for {area, figures} <- @areas do %>
                <tr class="grp">
                  <td colspan="5">{area}</td>
                </tr>
                <tr :for={f <- figures} data-figure={f.id}>
                  <td>{f.name}</td>
                  <td><code>{f.kind} {f.key}</code></td>
                  <td class="muted" data-writer>{f.writer || gettext("none yet")}</td>
                  <%= if f.found do %>
                    <td class="num last">{Parts.day(f.found.last)}</td>
                    <td class="num count">{f.found.count}</td>
                  <% else %>
                    <td class="num" colspan="2">
                      <span :if={f.writer} class="miss">{gettext("none arrived in this range")}</span>
                      <span :if={!f.writer} class="miss">{gettext("no writer reports it yet")}</span>
                    </td>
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
