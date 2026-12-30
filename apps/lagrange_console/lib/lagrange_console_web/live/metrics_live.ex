defmodule LagrangeConsoleWeb.MetricsLive do
  @moduledoc """
  Metrics (`monitoring-console/FR-009`, `FR-023`): every figure the platform
  knows how to record, by area, with its writer, status, last record and
  record count in the chosen range, or why it has none, and the chart kinds.
  """
  use LagrangeConsoleWeb, :live_view

  alias LagrangeConsole.{Catalog, Reads, Work}
  alias LagrangeConsoleWeb.{LivePage, Parts}

  @statuses ~w(stored file live draft missing)

  @impl Phoenix.LiveView
  def mount(_params, _session, socket),
    do: {:ok, socket |> assign(status: "all") |> LivePage.watch([]) |> load()}

  @impl Phoenix.LiveView
  def handle_event("status", %{"s" => s}, socket) when s in ["all" | @statuses],
    do: {:noreply, assign(socket, status: s)}

  def handle_event("status", _params, socket), do: {:noreply, socket}

  @impl Phoenix.LiveView
  def handle_info(message, socket) do
    case LivePage.message(message, socket) do
      {:reload, socket} -> {:noreply, load(socket)}
      {:wait, socket} -> {:noreply, socket}
    end
  end

  defp load(socket) do
    seconds = socket.assigns.range
    now = DateTime.utc_now()
    from = DateTime.add(now, -seconds)
    states = Reads.states(Enum.uniq(Catalog.state_kinds() ++ Work.kinds()))
    changes = Reads.changes(Catalog.state_kinds(), from)

    areas =
      for {area, figures} <- Catalog.figures(Reads.counts(seconds), states, changes, {from, now}),
          do: {area, Enum.map(figures, &Map.put(&1, :status, status(&1)))}

    assign(socket,
      areas: areas,
      counts: areas |> Enum.flat_map(&elem(&1, 1)) |> Enum.frequencies_by(& &1.status),
      total: areas |> Enum.map(&length(elem(&1, 1))) |> Enum.sum(),
      projects: Work.projects(states, socket.assigns.seen)
    )
  end

  defp status(%{writer: nil}), do: "missing"
  defp status(_figure), do: "stored"

  defp status_name("all"), do: gettext("all")
  defp status_name("stored"), do: gettext("stored")
  defp status_name("file"), do: gettext("file only")
  defp status_name("live"), do: gettext("read, not kept")
  defp status_name("draft"), do: gettext("in a draft")
  defp status_name("missing"), do: gettext("missing")

  defp tone("stored"), do: "ok"
  defp tone("file"), do: "run"
  defp tone("live"), do: "warn"
  defp tone("draft"), do: ""
  defp tone("missing"), do: "crit"

  defp shown(areas, "all"), do: areas

  defp shown(areas, status) do
    for {area, figures} <- areas,
        mine = Enum.filter(figures, &(&1.status == status)),
        mine != [],
        do: {area, mine}
  end

  defp kinds do
    [
      {gettext("Gauge over time"), gettext("line · area · step · bar"),
       gettext("CPU busy, memory, disk, network, run queue")},
      {gettext("Runs over time"), gettext("timeline (Gantt)"),
       gettext("tasks, checks, subagents, deploys per slot, with ETA")},
      {gettext("Parts of a total over time"), gettext("stacked area · stacked bar · 100 %"),
       gettext("spend per account, check hours, CPU by mode")},
      {gettext("Distribution"), gettext("boxplot · p50/p95 · scatter"),
       gettext("check step duration, time to answer")},
      {gettext("Age of open items"), gettext("dot strip on a log axis"),
       gettext("waiting items per kind")},
      {gettext("Share now"), gettext("bar · ring · treemap"),
       gettext("check time by step, spend by actor")},
      {gettext("Two measures per item"), gettext("scatter · bar"),
       gettext("check time against catches, estimate against actual tokens")},
      {gettext("Two dimensions"), gettext("heatmap · calendar"),
       gettext("busy hours per machine")},
      {gettext("Flow between states"), gettext("sankey"), gettext("OpenSpec draft to archived")},
      {gettext("Schedule with dependencies"), gettext("roadmap bars with links"),
       gettext("changes by forecast date, critical path")},
      {gettext("Use against a limit"), gettext("bullet · gauge"), gettext("account limits")},
      {gettext("Count and duration per day"), gettext("bars with lines on a second axis"),
       gettext("tasks landed and lead time")}
    ]
  end

  defp area("machines"), do: pgettext("area", "Machines")
  defp area("work"), do: pgettext("area", "Work")
  defp area("checks"), do: pgettext("area", "Checks")
  defp area("landing"), do: pgettext("area", "Landing")
  defp area("deploy"), do: pgettext("area", "Deploy")
  defp area("waiting"), do: pgettext("area", "Waiting")
  defp area("spend"), do: pgettext("area", "Spend")
  defp area("OpenSpec"), do: pgettext("area", "OpenSpec")
  defp area("delivery"), do: pgettext("area", "Delivery")
  defp area("platform"), do: pgettext("area", "Platform")
  defp area(other), do: other

  defp kind(:metric), do: gettext("metric")
  defp kind(:event), do: gettext("event")
  defp kind(:state), do: gettext("state")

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
  defp name("plan-items", _name), do: gettext("Plan items")
  defp name("turns", _name), do: gettext("Agent turns")
  defp name("outcomes", _name), do: gettext("Task outcomes")
  defp name("limits", _name), do: gettext("Account limits")
  defp name("changes", _name), do: gettext("Changes")
  defp name("run-queue", _name), do: gettext("BEAM run queue")
  defp name("load5", _name), do: gettext("Load average, 5 min")
  defp name("load15", _name), do: gettext("Load average, 15 min")
  defp name("cpu-mode", _name), do: gettext("CPU busy by mode")
  defp name("memory-size", _name), do: gettext("Memory size")
  defp name("page-cache", _name), do: gettext("Page cache")
  defp name("uptime", _name), do: gettext("Uptime")
  defp name("lane-runs", _name), do: gettext("Orchestrator lanes")
  defp name("gate-medians", _name), do: gettext("Gate medians")
  defp name("tasks-landed", _name), do: gettext("Tasks landed")
  defp name("land-batches", _name), do: gettext("Train landings")
  defp name("repairs", _name), do: gettext("Loop repairs")
  defp name("usage", _name), do: gettext("Agent usage by model")
  defp name("lane-setup", _name), do: gettext("Lane setup")
  defp name("lane-starts", _name), do: gettext("Lane starts")
  defp name("processes", _name), do: gettext("BEAM processes")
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
  defp hint("plan-items"), do: gettext("Planned steps that wait for a person.")

  defp hint("turns"),
    do: gettext("Each step of an AI assistant, with its volume of work and cost.")

  defp hint("outcomes"), do: gettext("How each task ended: accepted, failed or stopped.")
  defp hint("limits"), do: gettext("How much of each subscription's limit is used.")
  defp hint("changes"), do: gettext("Each planned improvement and its state.")

  defp hint("run-queue"),
    do:
      gettext(
        "Work waiting inside the platform for its turn; a growing queue means the platform falls behind."
      )

  defp hint("load5"),
    do: gettext("How many tasks wanted the processor at once, averaged over five minutes.")

  defp hint("load15"),
    do: gettext("How many tasks wanted the processor at once, averaged over fifteen minutes.")

  defp hint("cpu-mode"),
    do:
      gettext(
        "What the processor spends its time on: programs, the system, waiting for the disk or idling."
      )

  defp hint("memory-size"),
    do: gettext("How much memory the server has in total.")

  defp hint("page-cache"),
    do:
      gettext(
        "Memory the server uses to keep recently read files at hand; it is freed when programs need it."
      )

  defp hint("uptime"),
    do: gettext("How long the server has run since it last started.")

  defp hint("lane-runs"),
    do: gettext("Each workplace the coordinator opens for a task, with its result.")

  defp hint("gate-medians"),
    do: gettext("The usual length of each quality check, used for forecasts.")

  defp hint("tasks-landed"),
    do: gettext("Each finished task accepted into the main version.")

  defp hint("land-batches"),
    do: gettext("Each group of finished tasks accepted into the main version together.")

  defp hint("repairs"),
    do: gettext("Each time the work cycle fixed a problem on its own.")

  defp hint("usage"),
    do: gettext("How much AI work each model did, and what it cost.")

  defp hint("lane-setup"),
    do: gettext("How long it takes to prepare a workplace before a task starts.")

  defp hint("lane-starts"),
    do: gettext("Each time a workplace starts on a task.")

  defp hint("processes"),
    do:
      gettext(
        "How many small programs run inside the platform at once; a steady rise can mean a leak."
      )

  defp hint("memory-alarm"),
    do: gettext("Whether the server ran short of memory, and when.")

  defp hint("gate-step-summaries"),
    do: gettext("The stages of each quality check sent in one report, counted one by one.")

  defp hint(_id), do: ""

  @impl Phoenix.LiveView
  def render(assigns) do
    assigns = assign(assigns, n: &Map.get(assigns.counts, &1, 0))

    ~H"""
    <Layouts.app
      locale={@locale}
      address={@locale_address}
      page="Metrics"
      path="/metrics"
      project={@project}
      projects={@projects}
      range={@range}
    >
      <div class="kpis">
        <div class="kpi" id="kpi-found">
          <div class="l">
            {gettext("Metrics found")}<Parts.tip text={
              gettext(
                "Every figure the platform can record, where it comes from and when it was last recorded."
              )
            } />
          </div>
          <div class="v">{@total}</div>
          <div class="s">{gettext("in the code today")}</div>
        </div>
        <div class="kpi ok" id="kpi-stored">
          <div class="l">
            {gettext("Stored")}<Parts.tip text={
              gettext(
                "Figures kept in the database: they can be charted and compared over any period."
              )
            } />
          </div>
          <div class="v">{@n.("stored")}</div>
          <div class="s">{gettext("in Postgres, queryable")}</div>
        </div>
        <div class="kpi" id="kpi-file">
          <div class="l">
            {gettext("File only")}<Parts.tip text={
              gettext(
                "Figures written only to files in the repository: readable, but not charted over time yet."
              )
            } />
          </div>
          <div class="v">{@n.("file")}</div>
          <div class="s">{gettext("jsonl and tsv under the git dir")}</div>
        </div>
        <div class="kpi warn" id="kpi-live">
          <div class="l">
            {gettext("Read, not kept")}<Parts.tip text={
              gettext("Figures the console reads live and does not keep: their history is lost.")
            } />
          </div>
          <div class="v">{@n.("live")}</div>
          <div class="s">{gettext("kept once the machine records drafts land")}</div>
        </div>
        <div class="kpi" id="kpi-draft">
          <div class="l">
            {gettext("In a draft")}<Parts.tip text={
              gettext("Figures a planned change will start collecting.")
            } />
          </div>
          <div class="v">{@n.("draft")}</div>
          <div class="s">{gettext("machine records, CPU per step, batches, delivery figures")}</div>
        </div>
        <div class={["kpi", if(@n.("missing") > 0, do: "crit", else: "ok")]} id="kpi-missing">
          <div class="l">
            {gettext("Missing")}<Parts.tip text={
              gettext(
                "A figure marked as not collected is planned but not gathered yet; that is not an error."
              )
            } />
          </div>
          <div class="v">{@n.("missing")}</div>
          <div class="s">
            {if @n.("missing") > 0,
              do: gettext("need a new draft"),
              else: gettext("every gap has a draft")}
          </div>
        </div>
      </div>

      <div class="panel" id="catalog">
        <div class="ph">
          <h2>{gettext("What the platform collects")}</h2>
          <Parts.tip text={
            gettext(
              "Every figure the platform can record, where it comes from and when it was last recorded. A figure marked as not collected is planned but not gathered yet; that is not an error."
            )
          } />
          <span class="sub">
            {gettext("from the code today; the status says whether the console can show it")}
          </span>
          <div class="spacer"></div>
          <span class="seg" id="miSt" role="group" aria-label={gettext("Status")}>
            <button
              :for={s <- ["all" | ~w(stored file live draft missing)]}
              type="button"
              phx-click="status"
              phx-value-s={s}
              aria-pressed={to_string(s == @status)}
            >
              {status_name(s)}
            </button>
          </span>
        </div>
        <div class="tbl">
          <table class="t" id="miTbl">
            <thead>
              <tr>
                <th>{gettext("Metric")}</th>
                <th>{gettext("Source")}</th>
                <th>{gettext("Status")}</th>
                <th>{gettext("Note")}</th>
              </tr>
            </thead>
            <tbody>
              <%= for {area, figures} <- shown(@areas, @status) do %>
                <tr class="grp">
                  <td colspan="4">{area(area)}</td>
                </tr>
                <tr :for={f <- figures} data-figure={f.id} data-status={f.status}>
                  <td>
                    {name(f.id, f.name)}<Parts.tip :if={hint(f.id) != ""} text={hint(f.id)} />
                  </td>
                  <td class="wrap muted">
                    <span data-writer>{f.writer || gettext("none yet")}</span>
                    · {kind(f.kind)} <code>{f.key}</code>
                  </td>
                  <td><span class={["tag", tone(f.status)]}>{status_name(f.status)}</span></td>
                  <td class="wrap muted">
                    <%= cond do %>
                      <% f.found -> %>
                        {gettext("last %{day}", day: Format.day(f.found.last))} ·
                        <span class="count">{f.found.count}</span>
                        {ngettext("record", "records", f.found.count)}
                      <% f.writer -> %>
                        <span class="miss">{gettext("none arrived in this range")}</span>
                      <% true -> %>
                        <span class="miss">{gettext("no writer reports it yet")}</span>
                    <% end %>
                  </td>
                </tr>
              <% end %>
              <tr :if={shown(@areas, @status) == []}>
                <td colspan="4" class="muted">{gettext("none")}</td>
              </tr>
            </tbody>
          </table>
        </div>
      </div>

      <div class="panel" id="kinds">
        <div class="ph">
          <h2>{gettext("Data kind and the views that suit it")}</h2>
          <span class="sub">{gettext("each chart offers only its row's views")}</span>
        </div>
        <div class="tbl">
          <table class="t">
            <thead>
              <tr>
                <th>{gettext("Data kind")}</th>
                <th>{gettext("Views")}</th>
                <th>{gettext("Used for")}</th>
              </tr>
            </thead>
            <tbody>
              <tr :for={{kind, views, used} <- kinds()}>
                <td>{kind}</td>
                <td>{views}</td>
                <td class="muted">{used}</td>
              </tr>
            </tbody>
          </table>
        </div>
      </div>
    </Layouts.app>
    """
  end
end
