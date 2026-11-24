defmodule LagrangeConsoleWeb.OverviewLive do
  @moduledoc """
  Overview (`monitoring-console/FR-001`, `FR-008`, `FR-010`): each machine
  with its load and its actors' running work, the land queues, what waits,
  a timeline of the last hours, CPU and memory per machine, and the last
  deploy per target (`monitoring-console/FR-021`).
  """
  use LagrangeConsoleWeb, :live_view

  alias LagrangeConsole.{Figures, Reads, Waits, Work}
  alias LagrangeConsoleWeb.{Chart, LivePage, Parts}

  @windows [2, 4, 8, 12, 24]

  @impl Phoenix.LiveView
  def mount(_params, _session, socket) do
    actor = socket.assigns.current_user
    sources = Reads.sources(actor)

    {:ok,
     socket
     |> assign(sources: sources, hours: 8)
     |> LivePage.watch(Work.kinds() ++ Waits.kinds(), sources)
     |> load()}
  end

  @impl Phoenix.LiveView
  def handle_event("window", %{"hours" => hours}, socket) do
    hours = String.to_integer(hours)
    {:noreply, if(hours in @windows, do: socket |> assign(hours: hours) |> load(), else: socket)}
  end

  @impl Phoenix.LiveView
  def handle_info(message, socket) do
    case LivePage.message(message, socket) do
      {:reload, socket} -> {:noreply, load(socket)}
      {:wait, socket} -> {:noreply, socket}
    end
  end

  defp load(socket) do
    actor = socket.assigns.current_user
    now = DateTime.utc_now()
    scope = socket.assigns.project
    states = Reads.states(Work.kinds() ++ Waits.kinds() ++ ["openspec.change"], actor)
    sources = Reads.sources(actor)
    machines = Work.machines(sources, states, scope, now, socket.assigns.seen)
    waits = Waits.open(states, scope, now)

    changes =
      Reads.changes(Work.run_kinds(), DateTime.add(now, -socket.assigns.hours * 3600), actor)

    figures =
      for %{status: status, source: source} <- machines,
          status != :never,
          into: %{},
          do: {source.id, Figures.card(source)}

    runs = Enum.flat_map(machines, fn m -> Enum.flat_map(m.actors, & &1.runs) end)

    assign(socket,
      now: now,
      sources: sources,
      machines: machines,
      figures: figures,
      runs: runs,
      land:
        Work.land(
          states,
          scope,
          Reads.changes(["land.entry"], DateTime.add(now, -86_400), actor),
          now
        ),
      deploys: Work.deploys(states, scope, now),
      waits: Waits.summary(waits),
      timeline: Work.timeline(changes, states, socket.assigns.hours, scope, now),
      projects: Work.projects(states, socket.assigns.seen),
      windows: @windows,
      charts:
        for(
          %{status: status, source: s} <- machines,
          status != :never,
          id <- ["cpu-#{s.name}", "memory-#{s.name}"],
          do: {s.id, id}
        )
    )
  end

  @impl Phoenix.LiveView
  def render(assigns) do
    ~H"""
    <Layouts.app
      page="Overview"
      path="/"
      project={@project}
      projects={@projects}
      waiting={@waits.open}
    >
      <div class="kpis">
        <div class="kpi" id="kpi-running">
          <div class="l">Running now</div>
          <div class="v">
            {Enum.count(@runs, &(&1.kind in [:task, :sub]))} tasks · {Enum.count(
              @runs,
              &(&1.kind == :check)
            )} checks
          </div>
          <div class="s">{Enum.count(@runs, &(&1.kind == :sub))} by subagents</div>
        </div>
        <div class={["kpi", @waits.overdue > 0 && "crit"]} id="kpi-waiting">
          <div class="l">Waiting</div>
          <div class="v">{@waits.open}</div>
          <div class="s">{@waits.person} person only · oldest {Waits.age(@waits.oldest)}</div>
        </div>
        <div class="kpi" id="kpi-landing">
          <div class="l">Landing</div>
          <div class="v">{Enum.count(@land, & &1.landing)} in proof</div>
          <div class="s">{@land |> Enum.map(&length(&1.queued)) |> Enum.sum()} collecting</div>
        </div>
      </div>

      <div class="panel">
        <div class="ph">
          <h2>Machines and what runs on them</h2>
          <span class="sub">machine › loop, orchestrator, seat or deployer › running work, soonest end first</span>
        </div>
        <div class="cards" id="machines">
          <Parts.machine_card
            :for={m <- @machines}
            machine={m}
            figures={@figures[m.source.id]}
            now={@now}
          />
        </div>
      </div>

      <div class="ov">
        <div class="panel" id="landing">
          <div class="ph">
            <h2>Landing</h2><span class="sub">one queue per repo</span>
          </div>
          <Parts.land_queue :for={q <- @land} queue={q} now={@now} />
          <p :if={@land == []} class="explain">Nothing queued.</p>
        </div>
        <div class="panel">
          <div class="ph">
            <h2>Waiting for an answer</h2>
            <span class="sub">each dot is one open item, by age</span>
            <div class="spacer"></div>
            <a class="sub" href="/waiting">all {@waits.open} →</a>
          </div>
          <div class="pb"><Parts.wait_summary summary={@waits} /></div>
        </div>
      </div>

      <div class="panel" id="timeline">
        <div class="ph">
          <h2>Work over time</h2>
          <span class="sub">a lane per run, by machine and actor; the dashed part is the expected end left</span>
          <div class="spacer"></div>
          <span class="seg" role="group" aria-label="Window">
            <button
              :for={h <- @windows}
              type="button"
              phx-click="window"
              phx-value-hours={h}
              aria-pressed={to_string(h == @hours)}
            >
              {h}h
            </button>
          </span>
        </div>
        <div class="tl">
          <div :for={run <- @timeline} class={"k-#{run.kind}"} data-run={run.id}>
            <span class="ln">
              {run.label} · started {Calendar.strftime(run.since, "%H:%M")}
              <%= if run.ends_at && is_nil(run.ended_at) do %>
                · ends {Parts.until(run.ends_at, @now)}
              <% end %>
              <%= if is_nil(run.ends_at) && is_nil(run.ended_at) do %>
                · no expected end
              <% end %>
            </span>
            <div class="lane">
              <b style={bar(run.since, run.ended_at || @now, @hours, @now)}></b>
              <b
                :if={run.ends_at && is_nil(run.ended_at)}
                class="eta"
                style={bar(@now, run.ends_at, @hours, @now)}
              ></b>
            </div>
          </div>
          <p :if={@timeline == []} class="muted">No runs in this window.</p>
        </div>
      </div>

      <div class="three">
        <.live_component
          :for={m <- @machines}
          :if={m.status != :never}
          module={Chart}
          id={"cpu-#{m.name}"}
          title={"CPU busy %, #{m.name}"}
          unit="%"
          reader={Reads.reader(Figures.metrics().cpu, m.source)}
        />
        <.live_component
          :for={m <- @machines}
          :if={m.status != :never}
          module={Chart}
          id={"memory-#{m.name}"}
          title={"Memory used, #{m.name}"}
          unit="GB"
          reader={
            Reads.reader(Figures.metrics().memory, m.source, %{"system.memory.state" => "used"})
          }
        />
        <div class="panel" id="deploys">
          <div class="ph">
            <h2>Deploys</h2><span class="sub">last per target</span>
          </div>
          <div class="pb">
            <table :if={@deploys != []} class="t">
              <tr :for={d <- @deploys} data-target={d.target}>
                <td>{d.target}</td>
                <td data-status class={"st-#{d.status}"}>{deploy_status(d.status)}</td>
                <td data-sha>{d.sha && String.slice(d.sha, 0, 12)}</td>
                <td data-age>{Parts.ago(d.at, @now)}</td>
              </tr>
            </table>
            <p :if={@deploys == []} class="muted">
              {gettext("No deploy reported in 30 days. Deploys come from %{command}.",
                command: "mix host.deploy"
              )}
            </p>
          </div>
        </div>
      </div>
    </Layouts.app>
    """
  end

  defp deploy_status("running"), do: gettext("running")
  defp deploy_status("ok"), do: gettext("ok")
  defp deploy_status("failed"), do: gettext("failed")
  defp deploy_status(other), do: other

  defp bar(from, to, hours, now) do
    window = hours * 3600
    start = max(window - DateTime.diff(now, from), 0)
    stop = min(window - DateTime.diff(now, to), window)

    "left:#{Float.round(start * 100 / window, 2)}%;width:#{Float.round(max(stop - start, 0) * 100 / window, 2)}%"
  end
end
