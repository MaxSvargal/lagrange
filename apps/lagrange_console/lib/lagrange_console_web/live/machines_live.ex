defmodule LagrangeConsoleWeb.MachinesLive do
  @moduledoc """
  Machines (`monitoring-console/FR-001`, `FR-032`): one source at a time
  under a tab per enrolled source, with its facts, its utilisation and
  saturation, its disks' days until full, its work and busy hours.
  """
  use LagrangeConsoleWeb, :live_view

  alias LagrangeConsole.{Figures, Reads, Waits, Work}
  alias LagrangeConsoleWeb.{Chart, Format, LivePage, Parts, Plots}

  @windows [2, 8, 24]
  @m Figures.metrics()

  @impl Phoenix.LiveView
  def mount(_params, _session, socket) do
    sources = Reads.sources()

    {:ok,
     socket
     |> assign(sources: sources, name: nil, hours: 8)
     |> LivePage.watch(Work.kinds() ++ Waits.kinds(), sources)}
  end

  @impl Phoenix.LiveView
  def handle_params(params, _uri, socket),
    do: {:noreply, socket |> assign(name: params["name"]) |> load()}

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
      alarms: alarms(machines),
      windows: @windows,
      projects: Work.projects(states, socket.assigns.seen),
      waiting: states |> Waits.open(scope, now) |> length()
    )
    |> assign(details(machine, states, scope, now, socket.assigns.hours))
  end

  defp alarms(machines) do
    for m <- machines,
        m.status != :never,
        into: %{},
        do: {m.name, Figures.latest(m.source, @m.memory_alarm)}
  end

  defp raised?(alarm), do: is_number(alarm) and alarm > 0

  defp details(%{status: status, source: source} = machine, states, scope, now, hours)
       when status != :never do
    changes = Reads.changes(Work.run_kinds(), DateTime.add(now, -hours * 3600))
    names = Map.new(machine.sources, &{&1.id, machine.name})
    ids = MapSet.new(machine.sources, & &1.id)

    timeline =
      changes
      |> Work.timeline(states, hours, scope, now)
      |> Enum.filter(&MapSet.member?(ids, &1.source_id))

    %{
      card: Figures.card(source),
      cores: Figures.latest(source, @m.cores),
      load: Enum.map([@m.load, @m.load5, @m.load15], &Figures.latest(source, &1)),
      ram: Figures.latest(source, @m.memory_limit),
      uptime: Figures.latest(source, @m.uptime),
      processes: Figures.latest(source, @m.processes),
      run_queue: Figures.latest(source, @m.run_queue),
      modes: Figures.cpu_modes(source),
      disks: Figures.disks(source),
      busy: Figures.busy_hours(source, now),
      work: Plots.work(timeline, names, hours, now),
      charts:
        for(
          s <- machine.sources,
          id <- ~w(m-cpu m-load m-memory m-disk m-network m-beam),
          do: {s.id, id}
        )
    }
  end

  defp details(_machine, _states, _scope, _now, _hours), do: %{charts: []}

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
      range={@range}
    >
      <div class="panel">
        <nav class="tabs" role="tablist" aria-label={gettext("Machines")}>
          <a
            :for={m <- @machines}
            href={"/machines/#{m.name}"}
            role="tab"
            aria-selected={to_string(m == @machine)}
          >
            <span class={["st", to_string(m.status)]}></span>{m.name}
            <span
              :if={raised?(@alarms[m.name])}
              class="alarm"
              data-alarm
              title={gettext("memory alarm")}
            >!</span>
          </a>
        </nav>
        <p :if={@machines == []} class="idle">{gettext("No machine works on this project.")}</p>

        <section :if={@machine} id="machine">
          <div :if={@machine.status == :never} class="facts">
            <span class="status">{Parts.status(:never)}</span>
            <span class="role">{@machine.source.kind} · {@machine.source.owner}</span>
          </div>
          <%= if @machine.status == :never do %>
            <div class="pb">
              <p class="idle">
                {gettext(
                  "Known from its orchestrator's connection. No record has arrived, so there is no load, disk or work to show. The machine appears here on its own once its agent sends a first batch."
                )}
              </p>
            </div>
          <% else %>
            <.facts
              machine={@machine}
              cores={@cores}
              ram={if is_number(@ram), do: @ram, else: @card}
              alarm={@card.alarm}
              uptime={@uptime}
              now={@now}
            />
            <div class="mk"><.kpis {assigns} /></div>
            <div class="mgrid">
              <.live_component
                module={Chart}
                id="m-cpu"
                box
                title={gettext("CPU busy % by mode")}
                sub={gettext("utilisation, all cores = 100%")}
                tip={
                  gettext(
                    "How the processor's busy time splits: the work itself (user), the system's own work, waiting for the disk (iowait) and time taken by the host of a virtual machine (steal)."
                  )
                }
                range={@range}
                views={["stacked area", "line"]}
                axes={[%{pct: true}]}
                series={mode_series(@machine.source, @modes)}
              />
              <.live_component
                module={Chart}
                id="m-load"
                box
                title={gettext("Load against cores")}
                sub={gettext("saturation: runnable threads, above the line they wait")}
                tip={
                  gettext(
                    "How many tasks wanted the processor at once, against how many it can run. Above the line, work waits."
                  )
                }
                range={@range}
                views={["line", "step"]}
                axes={[%{name: gettext("runnable"), min: 0}]}
                marks={marks(@cores)}
                series={load_series(@machine.source, @cores)}
              />
              <.live_component
                module={Chart}
                id="m-memory"
                box
                title={gettext("Memory")}
                sub={gettext("used, page cache, free")}
                tip={
                  gettext(
                    "How the server's memory is used. The page cache holds recently read files and gives its room back when programs need it."
                  )
                }
                range={@range}
                views={["stacked area", "line"]}
                axes={[%{name: gettext("GB"), min: 0}]}
                series={memory_series(@machine.source)}
                bands={Figures.memory_alarm(@machine.source)}
              />
              <.live_component
                module={Chart}
                id="m-disk"
                box
                title={gettext("Disk used per mount")}
                sub={disk_sub(@disks)}
                tip={
                  gettext(
                    "How much of each disk is taken, and in how many days it fills at the pace of the last week. A full disk stops all work on the server."
                  )
                }
                range={@range}
                views={["line", "area"]}
                axes={[%{pct: true}]}
                series={disk_series(@machine.source, @disks)}
              />
              <.live_component
                module={Chart}
                id="m-network"
                box
                title={gettext("Network")}
                sub={gettext("received up, sent down")}
                tip={gettext("How much data the server receives and sends each second.")}
                range={@range}
                views={["area", "line"]}
                axes={[%{name: gettext("MB/s"), neg: true, unit: gettext("MB/s")}]}
                series={[
                  %{
                    name: gettext("received"),
                    reader: Figures.network_rate(@machine.source, "receive"),
                    scale: 1.0e-6
                  },
                  %{
                    name: gettext("sent"),
                    reader: Figures.network_rate(@machine.source, "transmit"),
                    scale: -1.0e-6
                  }
                ]}
              />
              <.live_component
                module={Chart}
                id="m-beam"
                box
                title={gettext("BEAM run queue and processes")}
                sub={gettext("scheduler saturation of the node")}
                tip={
                  gettext(
                    "Work waiting inside the platform for its turn, and how many processes it runs. A growing queue means the platform falls behind."
                  )
                }
                range={@range}
                views={["line", "step"]}
                axes={[
                  %{name: gettext("run queue"), min: 0},
                  %{name: gettext("processes"), thousands: true}
                ]}
                series={[
                  %{
                    name: gettext("BEAM run queue"),
                    reader: Reads.reader(metric(:run_queue), @machine.source)
                  },
                  %{
                    name: gettext("BEAM processes"),
                    reader: Reads.reader(metric(:processes), @machine.source),
                    axis: 1
                  }
                ]}
              />
            </div>
            <div style="padding:0 14px 14px;display:grid;gap:16px">
              <div>
                <div class="sub2">
                  <h3>{gettext("Work on this machine")}</h3>
                  <Parts.tip text={
                    gettext(
                      "Every task, check and deploy on this machine as a bar. A dashed end is the time still expected; red bars failed."
                    )
                  } />
                  <span class="d">{gettext("a lane per slot")}</span>
                  <span class="spacer"></span>
                  <div class="legend">
                    <span><i style="background:var(--c1)"></i>{gettext("task")}</span>
                    <span><i style="background:var(--c3)"></i>{gettext("check")}</span>
                    <span><i style="background:var(--c4)"></i>{gettext("subagent")}</span>
                    <span><i style="background:var(--c2)"></i>{gettext("deploy")}</span>
                  </div>
                  <span class="seg" id="mWin" role="group" aria-label={gettext("Window")}>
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
                <Chart.plot id="m-gantt" plot={@work} />
              </div>
              <div class="two">
                <div id="running">
                  <div class="sub2">
                    <h3>{gettext("Running now")}</h3>
                    <span class="d">
                      {gettext("%{count} runs, soonest end first",
                        count: @machine.actors |> Enum.map(&length(&1.runs)) |> Enum.sum()
                      )}
                    </span>
                  </div>
                  <Parts.actor :for={a <- @machine.actors} actor={a} now={@now} fold={false} />
                </div>
                <%= if @busy == :not_collected do %>
                  <div id="busy-hours">
                    <div class="sub2">
                      <h3>{gettext("Busy hours, last 4 weeks")}</h3>
                    </div>
                    <p class="idle"><Parts.miss /></p>
                  </div>
                <% else %>
                  <Chart.box
                    id="m-heat"
                    title={gettext("Busy hours, last 4 weeks")}
                    sub={gettext("CPU busy % per hour")}
                    tip={
                      gettext(
                        "When in the week the server is busiest: each cell is the average processor load of that weekday and hour over the last four weeks."
                      )
                    }
                    plot={heat(@busy, @now)}
                  />
                <% end %>
              </div>
            </div>
          <% end %>
        </section>
      </div>
    </Layouts.app>
    """
  end

  defp facts(assigns) do
    ~H"""
    <div class="facts" id="facts">
      <span class="status">{Parts.status(@machine.status)}</span>
      <span class="role" data-fact="enrolled">{@machine.source.kind} · {@machine.source.owner}</span>
      <span data-fact="os">{gettext("OS")} <Parts.miss /></span>
      <span data-fact="cores">{gettext("cores")}
      <b>{if is_number(@cores), do: round(@cores), else: "†"}</b></span>
      <span data-fact="memory">{gettext("RAM")} <b>{ram(@ram)}</b></span>
      <span data-fact="alarm">{gettext("memory alarm")} <b>{alarm(@alarm)}</b></span>
      <span data-fact="uptime">{gettext("up")}
      <b>{if is_number(@uptime), do: Format.duration(@uptime), else: "†"}</b></span>
      <span data-fact="agent">{gettext("agent")} <Parts.miss /></span>
      <span :if={@machine.source.last_received_at} data-fact="seen">
        {gettext("last batch")} <b>{Format.ago(@machine.source.last_received_at, @now)}</b>
      </span>
    </div>
    """
  end

  defp alarm(:not_collected), do: gettext("not collected yet")
  defp alarm(value), do: if(raised?(value), do: gettext("raised"), else: gettext("clear"))

  defp ram(bytes) when is_number(bytes), do: Format.gb(bytes)

  defp ram(%{memory: %{bytes: bytes, now: share}}) when is_number(share) and share > 0,
    do: Format.gb(bytes / share)

  defp ram(_), do: "†"

  defp kpis(assigns) do
    card = assigns.card
    cores = if is_number(assigns.cores), do: round(assigns.cores)
    [l1, l5, l15] = Enum.map(assigns.load, &(is_number(&1) && cores && &1 * cores))
    disk = if is_list(assigns.disks), do: Enum.max_by(assigns.disks, & &1.used, fn -> nil end)
    steal = steal(assigns.machine.source, assigns.modes)

    assigns =
      assign(assigns, c: cores, l1: l1, l5: l5, l15: l15, disk: disk, steal: steal, card: card)

    ~H"""
    <div
      class={["kpi", @card.cpu != :not_collected && kpi_tone(@card.cpu.now, 0.7, 0.85)]}
      id="kpi-cpu"
    >
      <div class="l">
        {gettext("CPU busy")}<Parts.tip text={
          gettext(
            "How busy the server's processor is, over all its cores. Near 100% for long means new work waits its turn."
          )
        } />
      </div>
      <div class="v">
        {if @card.cpu == :not_collected, do: "†", else: Format.percent(@card.cpu.now)}
      </div>
      <div class="s">
        {gettext("of %{count} cores", count: @c || "†")}
        <span :if={@steal}>· {gettext("steal %{share}", share: Format.percent(@steal))}</span>
      </div>
    </div>
    <div class={["kpi", @l1 && @c && @l1 > @c && "warn"]} id="kpi-load">
      <div class="l">
        {gettext("Load 1 / 5 / 15")}<Parts.tip text={
          gettext(
            "How many tasks wanted the processor at once, on average over the last 1, 5 and 15 minutes. Above the core count, work waits."
          )
        } />
      </div>
      <div class="v">{Enum.map_join([@l1, @l5, @l15], " / ", &load_text/1)}</div>
      <div class="s">{gettext("saturated above %{count}", count: @c || "†")}</div>
    </div>
    <div
      class={["kpi", @card.memory != :not_collected && kpi_tone(@card.memory.now, 0.75, 0.9)]}
      id="kpi-memory"
    >
      <div class="l">
        {gettext("Memory")}<Parts.tip text={
          gettext(
            "How much of the server's memory is in use. When it runs out, work slows down or stops."
          )
        } />
      </div>
      <%= if @card.memory == :not_collected do %>
        <div class="v">†</div>
        <div class="s"></div>
      <% else %>
        <div class="v">{Format.percent(@card.memory.now)}</div>
        <div class="s">
          {gettext("%{used} of %{total} · %{free} available",
            used: Format.gb(@card.memory.bytes),
            total: Format.gb(@card.memory.bytes / max(@card.memory.now, 0.0001)),
            free: Format.gb(@card.memory.bytes / max(@card.memory.now, 0.0001) - @card.memory.bytes)
          )}
        </div>
      <% end %>
    </div>
    <div
      class={["kpi", @disk && @disk.free && @disk.used / (@disk.used + @disk.free) > 0.8 && "warn"]}
      id="disks"
    >
      <div class="l">
        {gettext("Disk %{mount}", mount: (@disk && @disk.mount) || "")}<Parts.tip text={
          gettext(
            "How much of the fullest disk is taken and when it fills at the pace of the last week. A full disk stops all work on the server."
          )
        } />
      </div>
      <%= if @disk && @disk.free do %>
        <div class="v">{Format.percent(@disk.used / (@disk.used + @disk.free))}</div>
        <div class="s">
          {gettext("%{free} free", free: Format.gb(@disk.free))} · {full(@disk.full_in_days)}
        </div>
      <% else %>
        <div class="v"><Parts.miss /></div>
        <div class="s"></div>
      <% end %>
    </div>
    <div class="kpi" id="kpi-network">
      <div class="l">
        {gettext("Network")}<Parts.tip text={
          gettext("How much data the server receives and sends each second.")
        } />
      </div>
      <%= if @card.network == :not_collected do %>
        <div class="v">†</div>
        <div class="s">{gettext("MB/s")}</div>
      <% else %>
        <div class="v">
          ↓{Format.decimal(@card.network.rx / 1.0e6, 1)} ↑{Format.decimal(@card.network.tx / 1.0e6, 1)}
        </div>
        <div class="s">{gettext("MB/s")}</div>
      <% end %>
    </div>
    <div
      class={["kpi", is_number(@run_queue) && @c && @run_queue > @c / 2 && "warn"]}
      id="kpi-run-queue"
    >
      <div class="l">
        {gettext("BEAM run queue")}<Parts.tip text={
          gettext(
            "Work waiting inside the platform for its turn. A growing queue means the platform falls behind."
          )
        } />
      </div>
      <div class="v">{if is_number(@run_queue), do: round(@run_queue), else: "†"}</div>
      <div class="s">
        {gettext("%{count} runs now",
          count: @machine.actors |> Enum.map(&length(&1.runs)) |> Enum.sum()
        )}
      </div>
    </div>
    """
  end

  defp kpi_tone(v, _warn, crit) when v > crit, do: "crit"
  defp kpi_tone(v, warn, _crit) when v > warn, do: "warn"
  defp kpi_tone(_v, _warn, _crit), do: nil

  defp load_text(v) when is_number(v), do: Format.decimal(v, 1)
  defp load_text(_v), do: "†"

  defp metric(name), do: @m[name]

  defp steal(source, modes), do: if("steal" in modes, do: steal_now(source))

  defp steal_now(source) do
    case Reads.series(@m.cpu_mode, source, 3600).points
         |> Enum.filter(&Reads.tagged?(&1, %{"cpu.mode" => "steal"})) do
      [] -> nil
      points -> List.last(points).value
    end
  end

  defp mode_series(source, []),
    do: [%{name: gettext("busy"), reader: Reads.reader(@m.cpu, source)}]

  defp mode_series(source, modes),
    do:
      for(
        mode <- modes,
        do: %{name: mode, reader: Reads.reader(@m.cpu_mode, source, %{"cpu.mode" => mode})}
      )

  defp load_series(source, cores) do
    scale = if is_number(cores), do: cores, else: 1

    [
      %{name: gettext("load 1 min"), reader: Reads.reader(@m.load, source), scale: scale},
      %{name: gettext("load 5 min"), reader: Reads.reader(@m.load5, source), scale: scale},
      %{name: gettext("load 15 min"), reader: Reads.reader(@m.load15, source), scale: scale}
    ]
  end

  defp marks(cores) when is_number(cores),
    do: [%{y: round(cores), label: ngettext("%{count} core", "%{count} cores", round(cores))}]

  defp marks(_cores), do: []

  defp memory_series(source) do
    [
      %{
        name: gettext("used"),
        reader: Reads.reader(@m.memory, source, %{"system.memory.state" => "used"}),
        scale: 1.0e-9
      },
      %{name: gettext("page cache"), reader: Reads.reader(@m.page_cache, source), scale: 1.0e-9},
      %{
        name: gettext("free"),
        reader: Reads.reader(@m.memory, source, %{"system.memory.state" => "free"}),
        scale: 1.0e-9
      }
    ]
  end

  defp disk_series(source, disks) when is_list(disks),
    do: for(d <- disks, do: %{name: d.mount, reader: Figures.disk_share(source, d.mount)})

  defp disk_series(_source, _disks), do: []

  defp disk_sub(disks) when is_list(disks) and disks != [] do
    d = Enum.max_by(disks, & &1.used)

    if d.full_in_days,
      do:
        gettext("%{mount} full in ~%{count} d at the 7-day rate",
          mount: d.mount,
          count: round(d.full_in_days)
        ),
      else: gettext("%{mount} not filling at the 7-day rate", mount: d.mount)
  end

  defp disk_sub(_disks), do: nil

  defp full(nil), do: gettext("not filling")
  defp full(days), do: gettext("full in ~%{count} d", count: round(days))

  defp heat(busy, now) do
    %{
      kind: "heat",
      views: ["heatmap", "calendar"],
      rows: [
        gettext("Mon"),
        gettext("Tue"),
        gettext("Wed"),
        gettext("Thu"),
        gettext("Fri"),
        gettext("Sat"),
        gettext("Sun")
      ],
      cells: busy.cells,
      days: busy.days,
      from: now |> DateTime.add(-27 * 86_400) |> DateTime.to_date() |> Date.to_iso8601(),
      to: now |> DateTime.to_date() |> Date.to_iso8601()
    }
  end
end
