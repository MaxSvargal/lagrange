defmodule LagrangeConsoleWeb.OverviewLive do
  @moduledoc """
  Overview (`monitoring-console/FR-001`, `FR-008`, `FR-010`): each machine
  with its load and its actors' running work, the land queues, what waits,
  a timeline of the last hours and CPU and memory per machine.
  """
  use LagrangeConsoleWeb, :live_view

  alias LagrangeConsole.{Figures, Reads, Waits, Work}
  alias LagrangeConsoleWeb.{Chart, LivePage, Parts}

  @windows [2, 4, 8, 12, 24]

  @impl Phoenix.LiveView
  def mount(_params, _session, socket) do
    sources = Reads.sources()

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
    now = DateTime.utc_now()
    scope = socket.assigns.project
    states = Reads.states(Work.kinds() ++ Waits.kinds() ++ ["openspec.change"])
    sources = Reads.sources()
    machines = Work.machines(sources, states, scope, now, socket.assigns.seen)
    waits = Waits.open(states, scope, now)

    changes =
      Reads.changes(Work.run_kinds(), DateTime.add(now, -socket.assigns.hours * 3600))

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
      land: Work.land(states, scope),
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
      locale={@locale}
      address={@locale_address}
      page="Overview"
      path="/"
      project={@project}
      projects={@projects}
      waiting={@waits.open}
    >
      <:lead>
        {gettext(
          "What is happening right now: which servers work, what each is busy with, what waits for a decision and what is about to join the main version of the product. Start the day here; a red figure means something waits too long."
        )}
      </:lead>
      <div class="kpis">
        <div class="kpi" id="kpi-running">
          <div class="l">{gettext("Running now")}</div>
          <p class="hint">
            {gettext("How many tasks and quality checks are under way at this moment.")}
          </p>
          <div class="v">
            {gettext("%{tasks} tasks · %{checks} checks",
              tasks: Enum.count(@runs, &(&1.kind in [:task, :sub])),
              checks: Enum.count(@runs, &(&1.kind == :check))
            )}
          </div>
          <div class="s">
            {gettext("%{count} by subagents", count: Enum.count(@runs, &(&1.kind == :sub)))}
          </div>
        </div>
        <div class={["kpi", @waits.overdue > 0 && "crit"]} id="kpi-waiting">
          <div class="l">{gettext("Waiting")}</div>
          <p class="hint">
            {gettext(
              "Questions and pauses that hold work until someone answers; red when one waits too long."
            )}
          </p>
          <div class="v">{@waits.open}</div>
          <div class="s">
            {gettext("%{person} person only · oldest %{age}",
              person: @waits.person,
              age: Format.duration(@waits.oldest)
            )}
          </div>
        </div>
        <div class="kpi" id="kpi-landing">
          <div class="l">{gettext("Landing")}</div>
          <p class="hint">
            {gettext("Changes in their last check before they join the main version of the product.")}
          </p>
          <div class="v">{gettext("%{count} in proof", count: Enum.count(@land, & &1.landing))}</div>
          <div class="s">
            {gettext("%{count} collecting",
              count: @land |> Enum.map(&length(&1.queued)) |> Enum.sum()
            )}
          </div>
        </div>
      </div>

      <div class="panel">
        <div class="ph">
          <h2>{gettext("Machines and what runs on them")}</h2>
          <span class="sub">
            {gettext(
              "machine › loop, orchestrator, seat or deployer › running work, soonest end first"
            )}
          </span>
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
            <h2>{gettext("Landing")}</h2><span class="sub">{gettext("one queue per repo")}</span>
          </div>
          <Parts.land_queue :for={q <- @land} queue={q} now={@now} />
          <p :if={@land == []} class="explain">
            {gettext(
              "Nothing is queued to join the main version. That is normal between batches of work."
            )}
          </p>
        </div>
        <div class="panel">
          <div class="ph">
            <h2>{gettext("Waiting for an answer")}</h2>
            <span class="sub">{gettext("each dot is one open item, by age")}</span>
            <div class="spacer"></div>
            <a class="sub" href="/waiting">{gettext("all %{count}", count: @waits.open)} →</a>
          </div>
          <div class="pb"><Parts.wait_summary summary={@waits} /></div>
        </div>
      </div>

      <div class="panel" id="timeline">
        <div class="ph">
          <h2>{gettext("Work over time")}</h2>
          <span class="sub">
            {gettext("a lane per run, by machine and actor; the dashed part is the expected end left")}
          </span>
          <div class="spacer"></div>
          <span class="seg" role="group" aria-label={gettext("Window")}>
            <button
              :for={h <- @windows}
              type="button"
              phx-click="window"
              phx-value-hours={h}
              aria-pressed={to_string(h == @hours)}
            >
              {ngettext("%{count}h", "%{count}h", h)}
            </button>
          </span>
        </div>
        <div class="tl">
          <div :for={run <- @timeline} class={"k-#{run.kind}"} data-run={run.id}>
            <span class="ln">
              {gettext("%{label} · started %{time}",
                label: run.label,
                time: Calendar.strftime(run.since, "%H:%M")
              )}
              <%= if run.ends_at && is_nil(run.ended_at) do %>
                · {gettext("ends %{when}", when: Format.until(run.ends_at, @now))}
              <% end %>
              <%= if is_nil(run.ends_at) && is_nil(run.ended_at) do %>
                · {gettext("no expected end")}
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
          <p :if={@timeline == []} class="muted">
            {gettext(
              "No work ran in this period. Either nothing was planned or work is paused; the Waiting page shows what holds it."
            )}
          </p>
        </div>
      </div>

      <div class="three">
        <.live_component
          :for={m <- @machines}
          :if={m.status != :never}
          module={Chart}
          id={"cpu-#{m.name}"}
          title={gettext("CPU busy %, %{machine}", machine: m.name)}
          hint={
            gettext("How busy the server's processor is; near 100 % for long means work queues up.")
          }
          unit="%"
          reader={Reads.reader(Figures.metrics().cpu, m.source)}
        />
        <.live_component
          :for={m <- @machines}
          :if={m.status != :never}
          module={Chart}
          id={"memory-#{m.name}"}
          title={gettext("Memory used, %{machine}", machine: m.name)}
          hint={
            gettext(
              "How much of the server's memory is in use; when it runs out, work slows down or stops."
            )
          }
          unit="GB"
          reader={
            Reads.reader(Figures.metrics().memory, m.source, %{"system.memory.state" => "used"})
          }
        />
        <div class="panel" id="deploys">
          <div class="ph">
            <h2>{gettext("Deploys")}</h2><span class="sub">{gettext("last per target")}</span>
            <p class="hint">
              {gettext("When a new version of the product was last released to each place it runs.")}
            </p>
          </div>
          <div class="pb"><Parts.miss /></div>
        </div>
      </div>
    </Layouts.app>
    """
  end

  defp bar(from, to, hours, now) do
    window = hours * 3600
    start = max(window - DateTime.diff(now, from), 0)
    stop = min(window - DateTime.diff(now, to), window)

    "left:#{Float.round(start * 100 / window, 2)}%;width:#{Float.round(max(stop - start, 0) * 100 / window, 2)}%"
  end
end
