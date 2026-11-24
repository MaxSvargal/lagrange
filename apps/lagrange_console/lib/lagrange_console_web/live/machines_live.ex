defmodule LagrangeConsoleWeb.MachinesLive do
  @moduledoc """
  Machines (`monitoring-console/FR-001`, `FR-032`): one source at a time
  under a tab per enrolled source, with its facts, its utilisation and
  saturation, its disks' days until full, and every run on it now.
  """
  use LagrangeConsoleWeb, :live_view

  alias LagrangeConsole.{Figures, Reads, Waits, Work}
  alias LagrangeConsoleWeb.{Chart, LivePage, Parts}

  @impl Phoenix.LiveView
  def mount(_params, _session, socket) do
    sources = Reads.sources()

    {:ok,
     socket
     |> assign(sources: sources, name: nil)
     |> LivePage.watch(Work.kinds() ++ Waits.kinds(), sources)}
  end

  @impl Phoenix.LiveView
  def handle_params(params, _uri, socket),
    do: {:noreply, socket |> assign(name: params["name"]) |> load()}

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

    machine =
      Enum.find(machines, fn m ->
        socket.assigns.name in [m.name | Enum.map(m.sources, & &1.name)]
      end) || List.first(machines)

    socket
    |> assign(
      now: now,
      sources: sources,
      machines: machines,
      machine: machine,
      projects: Work.projects(states, socket.assigns.seen),
      waiting: states |> Waits.open(scope, now) |> length()
    )
    |> assign(details(machine, states, scope, now))
  end

  defp details(%{status: status, source: source}, states, scope, now)
       when status != :never do
    changes = Reads.changes(Work.run_kinds(), DateTime.add(now, -8 * 3600))

    %{
      cores: Figures.latest(source, Figures.metrics().cores),
      disks: Figures.disks(source),
      timeline:
        changes
        |> Work.timeline(states, 8, scope, now)
        |> Enum.filter(&(&1.source_id == source.id)),
      charts:
        for(
          id <- ~w(chart-cpu chart-load chart-memory chart-network chart-run-queue),
          do: {source.id, id}
        )
    }
  end

  defp details(_machine, _states, _scope, _now),
    do: %{cores: :not_collected, disks: :not_collected, timeline: [], charts: []}

  @impl Phoenix.LiveView
  def render(assigns) do
    ~H"""
    <Layouts.app
      locale={@locale}
      address={@locale_address}
      page="Machines"
      path={if @machine, do: "/machines/#{@machine.name}", else: "/machines"}
      project={@project}
      projects={@projects}
      waiting={@waiting}
    >
      <:lead>
        {gettext(
          "Each server the platform works on, how busy it is and how soon its disk fills. An overloaded or nearly full server slows every task on it, so trouble shows here before it costs time."
        )}
      </:lead>
      <div class="panel">
        <nav class="tabs" role="tablist" aria-label={gettext("Machines")}>
          <a
            :for={m <- @machines}
            href={"/machines/#{m.name}"}
            role="tab"
            aria-selected={to_string(m == @machine)}
          >
            <span class={["st", to_string(m.status)]}></span>{m.name}
          </a>
        </nav>
        <p :if={@machines == []} class="explain">
          {gettext("No server works on this project yet. Choose all projects to see every server.")}
        </p>

        <section :if={@machine} id="machine">
          <div class="chd">
            <span class={["st", to_string(@machine.status)]}></span>
            <span class="name">{@machine.name}</span>
            <span class="role">{@machine.source.kind} · {@machine.source.owner}</span>
            <span class="status">{Parts.status(@machine.status)}</span>
            <span :if={@machine.source.last_received_at} class="muted">
              {gettext("last batch %{ago}", ago: Format.ago(@machine.source.last_received_at, @now))}
            </span>
          </div>
          <Parts.pools machine={@machine} />

          <%= if @machine.status == :never do %>
            <div class="pb">
              <p class="idle">
                {gettext(
                  "Enrolled for %{owner}. No record has arrived, so there is no load, disk or work to show. If this server should be running, check that its data collection program is on.",
                  owner: @machine.source.owner
                )}
              </p>
            </div>
          <% else %>
            <div class="facts" id="facts">
              <span data-fact="enrolled">{gettext("enrolled as %{kind}", kind: @machine.source.kind)}</span>
              <span data-fact="cores">{gettext("cores")}
              <b><%= if @cores == :not_collected do %>
                <Parts.miss />
              <% else %>
                {round(@cores)}
              <% end %></b></span>
              <span data-fact="os">{gettext("OS")} <Parts.miss /></span>
              <span data-fact="memory">{gettext("RAM")} <Parts.miss /></span>
              <span data-fact="uptime">{gettext("up")} <Parts.miss /></span>
              <span data-fact="agent">{gettext("agent")} <Parts.miss /></span>
            </div>

            <div class="panel" id="disks">
              <div class="ph">
                <h2>{gettext("Disk used per mount")}</h2><span class="sub">{gettext(
                  "days until full at the last 7 days' rate"
                )}</span>
              </div>
              <div class="pb">
                <%= if @disks == :not_collected do %>
                  <Parts.miss />
                <% else %>
                  <ul class="rows">
                    <li :for={d <- @disks} data-mount={d.mount}>
                      <span class="grow">{d.mount}</span>
                      <span class="num">{gettext("%{amount} used", amount: Format.gb(d.used))}</span>
                      <span class="free"><%= if d.free do %>
                        {gettext("%{amount} free", amount: Format.gb(d.free))}
                      <% else %>
                        <Parts.miss />
                      <% end %></span>
                      <span class="full">{full(d.full_in_days)}</span>
                    </li>
                  </ul>
                <% end %>
              </div>
            </div>

            <div class="mgrid">
              <.live_component
                module={Chart}
                id="chart-cpu"
                title={gettext("CPU busy %, all cores = 100 %")}
                hint={
                  gettext(
                    "How busy the server's processor is; near 100 % for long means work queues up."
                  )
                }
                unit="%"
                reader={Reads.reader(Figures.metrics().cpu, @machine.source)}
              />
              <div class="panel" id="cpu-by-mode">
                <div class="ph">
                  <h2>{gettext("CPU busy % by mode")}</h2>
                </div>
                <div class="pb"><Parts.miss /></div>
              </div>
              <.live_component
                module={Chart}
                id="chart-load"
                title={gettext("Load against %{cores}", cores: cores(@cores))}
                hint={
                  gettext(
                    "How many tasks wanted the processor at once, against how many it can run; above that, work waits."
                  )
                }
                reader={Reads.reader(Figures.metrics().load, @machine.source)}
              />
              <.live_component
                module={Chart}
                id="chart-memory"
                title={gettext("Memory used")}
                hint={
                  gettext(
                    "How much of the server's memory is in use; when it runs out, work slows down or stops."
                  )
                }
                unit="GB"
                reader={
                  Reads.reader(Figures.metrics().memory, @machine.source, %{
                    "system.memory.state" => "used"
                  })
                }
              />
              <div class="panel" id="page-cache">
                <div class="ph">
                  <h2>{gettext("Page cache")}</h2>
                </div>
                <div class="pb"><Parts.miss /></div>
              </div>
              <.live_component
                module={Chart}
                id="chart-network"
                title={gettext("Network")}
                hint={gettext("How much data the server sends and receives each second.")}
                reader={Reads.reader(Figures.metrics().network, @machine.source)}
              />
              <.live_component
                module={Chart}
                id="chart-run-queue"
                title={gettext("BEAM run queue")}
                hint={
                  gettext(
                    "Work waiting inside the platform for its turn; a growing queue means the platform falls behind."
                  )
                }
                reader={Reads.reader(Figures.metrics().run_queue, @machine.source)}
              />
              <div class="panel" id="beam-processes">
                <div class="ph">
                  <h2>{gettext("BEAM processes")}</h2>
                </div>
                <div class="pb"><Parts.miss /></div>
              </div>
            </div>

            <div class="two">
              <div class="panel" id="running">
                <div class="ph">
                  <h2>{gettext("Running now")}</h2><span class="sub">{gettext("soonest end first")}</span>
                </div>
                <Parts.actor :for={a <- @machine.actors} actor={a} now={@now} fold={false} />
                <p :if={@machine.actors == []} class="idle">
                  {gettext("Nothing is running now. That is normal when there is no work for it.")}
                </p>
              </div>
              <div class="panel" id="busy-hours">
                <div class="ph">
                  <h2>{gettext("Busy hours, last 4 weeks")}</h2>
                </div>
                <div class="pb"><Parts.miss /></div>
              </div>
            </div>

            <div class="panel" id="timeline">
              <div class="ph">
                <h2>{gettext("Work on this machine")}</h2><span class="sub">{gettext("last 8 hours")}</span>
              </div>
              <div class="tl">
                <div :for={run <- @timeline} class={"k-#{run.kind}"} data-run={run.id}>
                  <span class="ln">
                    {gettext("%{label} · started %{time}",
                      label: run.label,
                      time: Calendar.strftime(run.since, "%H:%M")
                    )}
                  </span>
                </div>
                <p :if={@timeline == []} class="muted">
                  {gettext(
                    "No work ran in this period. Either nothing was planned or work is paused; the Waiting page shows what holds it."
                  )}
                </p>
              </div>
            </div>
          <% end %>
        </section>
      </div>
    </Layouts.app>
    """
  end

  defp cores(:not_collected), do: gettext("cores")
  defp cores(n), do: ngettext("%{count} core", "%{count} cores", round(n))

  defp full(nil), do: gettext("not filling")

  defp full(days),
    do: ngettext("full in about %{count} day", "full in about %{count} days", round(days))
end
