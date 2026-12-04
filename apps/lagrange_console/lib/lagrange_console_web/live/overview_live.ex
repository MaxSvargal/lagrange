defmodule LagrangeConsoleWeb.OverviewLive do
  @moduledoc """
  Overview (`monitoring-console/FR-001`, `FR-008`, `FR-010`): each machine
  with its load and its actors' running work, the land queues, what waits,
  the work timeline, CPU and memory per machine, and the last deploy per
  target (`monitoring-console/FR-021`).
  """
  use LagrangeConsoleWeb, :live_view

  alias LagrangeConsole.{Figures, GateSteps, Reads, Spend, Waits, Work}
  alias LagrangeConsoleWeb.{Chart, LivePage, Parts, Plots}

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
    states = Reads.states(Work.kinds() ++ Waits.kinds() ++ ["openspec.change", "account.limit"])
    sources = Reads.sources()
    machines = Work.machines(sources, states, scope, now, socket.assigns.seen)
    live = Enum.filter(machines, &(&1.status != :never))
    hours = socket.assigns.hours
    changes = Reads.changes(Work.run_kinds(), DateTime.add(now, -hours * 3600))
    names = for m <- machines, s <- m.sources, into: %{}, do: {s.id, m.name}
    hosts = for s <- sources, into: %{}, do: {s.id, s.name}
    runs = Enum.flat_map(machines, fn m -> Enum.flat_map(m.actors, & &1.runs) end)
    turns = Reads.events(["loop_turn"], 7 * 86_400, scope)

    assign(socket,
      now: now,
      sources: sources,
      machines: machines,
      live: live,
      figures: Map.new(live, &{&1.source.id, Figures.card(&1.source)}),
      runs: runs,
      cap: Enum.sum(for m <- machines, a <- m.actors, do: max(a.slots || 0, length(a.runs))),
      land:
        Work.land(states, scope, Reads.changes(["land.entry"], DateTime.add(now, -86_400)), now),
      deploys: Work.deploys(states, scope, now),
      waits: states |> Waits.open(scope, now) |> Waits.summary(),
      checks: GateSteps.build(Reads.gate_steps(86_400, scope), hosts),
      spend: Spend.totals(turns),
      spent_changes:
        turns |> Enum.map(& &1.change) |> Enum.reject(&is_nil/1) |> Enum.uniq() |> length(),
      limit: states |> Spend.limits() |> List.first(),
      work: Plots.work(Work.timeline(changes, states, hours, scope, now), names, hours, now),
      projects: Work.projects(states, socket.assigns.seen),
      windows: @windows,
      charts: for(m <- live, s <- m.sources, id <- ["cpu-all", "memory-all"], do: {s.id, id})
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
      range={@range}
    >
      <div class="kpis">
        <div class="kpi" id="kpi-running">
          <div class="l">
            {gettext("Running now")}
            <Parts.tip text={
              gettext(
                "How many tasks and quality checks are under way at this moment, and how many of the machines' work slots they take."
              )
            } />
          </div>
          <div class="v">
            {gettext("%{tasks} tasks · %{checks} checks",
              tasks: Enum.count(@runs, &(&1.kind in [:task, :sub])),
              checks: Enum.count(@runs, &(&1.kind == :check))
            )}
          </div>
          <div class="s">
            {gettext("%{count} by subagents · slots %{busy} of %{cap}",
              count: Enum.count(@runs, &(&1.kind == :sub)),
              busy: length(@runs),
              cap: @cap
            )}
          </div>
        </div>
        <.landing_kpi queue={List.first(@land)} now={@now} />
        <div class={["kpi", @waits.overdue > 0 && "crit"]} id="kpi-waiting">
          <div class="l">
            {gettext("Waiting")}
            <Parts.tip text={
              gettext(
                "Questions and pauses that hold work until someone answers. Red when one waits too long."
              )
            } />
          </div>
          <div class="v">{@waits.open}</div>
          <div class="s">
            {gettext("%{person} person only · oldest %{age}",
              person: @waits.person,
              age: Format.duration(@waits.oldest)
            )}
          </div>
        </div>
        <div class="kpi warn" id="kpi-checks">
          <div class="l">
            {gettext("Checks, 24 h")}
            <Parts.tip text={
              gettext(
                "Of the quality checks run in the last day, the share that failed; the machine time they took and the time the cache and skipped steps saved."
              )
            } />
          </div>
          <div class="v">{checks_failed(@checks)}</div>
          <div class="s">
            {gettext("%{wall} wall · %{saved} saved",
              wall: Format.hours(@checks.wall / 3600),
              saved: Format.hours(@checks.saved / 3600)
            )}
          </div>
        </div>
        <div class="kpi" id="kpi-spend">
          <div class="l">
            {gettext("Spend, week")}
            <Parts.tip text={
              gettext(
                "What the agents' work cost over the last 7 days, the share of the account limit it used and the average cost of one change."
              )
            } />
          </div>
          <div class="v">{Format.usd(@spend.usd)}</div>
          <div class="s">
            <%= if @limit do %>
              {gettext("%{share} of the shared limit", share: Format.percent(@limit.used))} ·
            <% end %>
            {gettext("%{amount} per change",
              amount: Format.usd(if(@spent_changes > 0, do: @spend.usd / @spent_changes, else: 0))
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
          <div class="spacer"></div>
          <.kinds />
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
            <h2>{gettext("Landing")}</h2>
            <span class="sub">{gettext("one queue per repo")}</span>
          </div>
          <p class="explain">
            {gettext(
              "While a batch runs its heavy proof, finished lanes pass the cheap checks and collect. When the proof ends, the lander cuts up to K of them into one batch and proves the merge once; a red batch is bisected to its culprit."
            )}
          </p>
          <Parts.land_queue :for={q <- @land} queue={q} now={@now} />
          <p :if={@land == []} class="idle">{gettext("Nothing is queued to land.")}</p>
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

      <Chart.panel
        id="gantt"
        title={gettext("Work over time")}
        sub={
          gettext(
            "a lane per slot, banded by loop, orchestrator or seat; the dashed part is the ETA left; scroll to zoom"
          )
        }
        tip={
          gettext(
            "Every task, check and deploy of the chosen hours as a bar on its machine. A dashed end is the time still expected; red bars failed."
          )
        }
        plot={@work}
      >
        <:extra>
          <div class="legend">
            <span><i style="background:var(--crit)"></i>{gettext("failed")}</span>
            <span><i class="eta"></i>{gettext("ETA")}</span>
          </div>
          <.kinds />
          <span class="seg" id="gWin" role="group" aria-label={gettext("Window")}>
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
        </:extra>
      </Chart.panel>

      <div class="three">
        <div>
          <.live_component
            module={Chart}
            id="cpu-all"
            title={gettext("CPU busy %, by machine")}
            tip={
              gettext(
                "How busy each server's processor is. Near 100% for long means new work waits its turn."
              )
            }
            range={@range}
            views={["line", "area", "step"]}
            axes={[%{pct: true}]}
            marks={[%{y: 0.85, all: true}]}
            series={
              for m <- @live,
                  do: %{name: m.name, reader: Reads.reader(Figures.metrics().cpu, m.source)}
            }
          />
        </div>
        <div>
          <.live_component
            module={Chart}
            id="memory-all"
            title={gettext("Memory used, by machine")}
            tip={
              gettext(
                "How much of each server's memory is in use, without the page cache. When it runs out, work slows down or stops."
              )
            }
            range={@range}
            views={["line", "area", "step"]}
            axes={[%{pct: true}]}
            series={for m <- @live, do: %{name: m.name, reader: Figures.memory_share(m.source)}}
          />
        </div>
        <div class="panel" id="deploys">
          <div class="ph">
            <h2>{gettext("Deploys")}</h2>
            <Parts.tip text={
              gettext("When a new version of the product was last released to each place it runs.")
            } />
            <span class="sub">{gettext("last per target")}</span>
          </div>
          <div class="pb">
            <ul class="rows">
              <li :for={d <- @deploys} data-target={d.target}>
                <span data-status class={["tag", tone(d.status)]}>{deploy_status(d.status)}</span>
                <span class="grow">
                  <b>{d.target}</b><br /><span data-sha class="muted">{d.sha &&
                    String.slice(d.sha, 0, 12)}</span>
                </span>
                <span data-age class="muted">{Format.ago(d.at, @now)}</span>
              </li>
              <li :if={@deploys == []} class="muted">{gettext("none in this project")}</li>
            </ul>
          </div>
        </div>
      </div>
    </Layouts.app>
    """
  end

  attr(:queue, :map, default: nil)
  attr(:now, :any, required: true)

  defp landing_kpi(%{queue: %{landing: %{} = landing}} = assigns) do
    step = Enum.find(assigns.queue.steps, & &1.current)
    assigns = assign(assigns, landing: landing, step: step)

    ~H"""
    <div class="kpi" id="kpi-landing">
      <div class="l">
        {gettext("Landing %{repo}", repo: @queue.repo)}
        <Parts.tip text={
          gettext(
            "The change now in its last check before it joins the main version of the product, how far that check is and how many changes wait for the next batch."
          )
        } />
      </div>
      <div class="v">{@landing["step"]} {step_share(@step, @landing, @now)}</div>
      <div class="s">
        {gettext("%{count} in batch", count: 1)}
        <span :if={@landing["ends_at"]}>· {gettext("main ~%{time}",
          time: Calendar.strftime(@landing["ends_at"], "%H:%M")
        )}</span>
        · {gettext("%{count} collecting", count: length(@queue.queued))}
      </div>
    </div>
    """
  end

  defp landing_kpi(assigns) do
    ~H"""
    <div class="kpi" id="kpi-landing">
      <div class="l">
        {gettext("Landing")}
        <Parts.tip text={
          gettext("The change now in its last check before it joins the main version of the product.")
        } />
      </div>
      <div class="v">{gettext("idle")}</div>
      <div class="s">
        {gettext("%{count} collecting", count: (@queue && length(@queue.queued)) || 0)}
      </div>
    </div>
    """
  end

  defp step_share(%{at: at}, %{"ends_at" => %DateTime{} = ends_at}, now) do
    total = max(DateTime.diff(ends_at, at), 1)
    Format.percent(min(DateTime.diff(now, at) / total, 1))
  end

  defp step_share(_step, _landing, _now), do: ""

  defp kinds(assigns) do
    ~H"""
    <div class="legend">
      <span><i style="background:var(--c1)"></i>{gettext("task")}</span>
      <span><i style="background:var(--c3)"></i>{gettext("check")}</span>
      <span><i style="background:var(--c4)"></i>{gettext("subagent")}</span>
      <span><i style="background:var(--c2)"></i>{gettext("deploy")}</span>
    </div>
    """
  end

  defp checks_failed(%{steps: steps}) do
    runs = steps |> Enum.map(& &1.runs) |> Enum.sum()
    failed = steps |> Enum.map(& &1.failed) |> Enum.sum()

    if runs > 0,
      do: gettext("%{share} failed", share: Format.percent(failed / runs)),
      else: gettext("none ran")
  end

  defp tone("ok"), do: "ok"
  defp tone("running"), do: "run"
  defp tone("failed"), do: "crit"
  defp tone(_status), do: nil

  defp deploy_status("running"), do: gettext("running")
  defp deploy_status("ok"), do: gettext("ok")
  defp deploy_status("failed"), do: gettext("failed")
  defp deploy_status(other), do: other
end
