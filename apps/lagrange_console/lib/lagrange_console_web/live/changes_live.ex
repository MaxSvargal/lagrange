defmodule LagrangeConsoleWeb.ChangesLive do
  @moduledoc """
  Changes (`monitoring-console/FR-003`): each repository's changes counted
  by status, their schedule with dependency links and critical path, the
  estimate against actual tokens, and every change with its forecast.
  """
  use LagrangeConsoleWeb, :live_view

  alias LagrangeConsole.{Reads, Schedule, Work}
  alias LagrangeConsoleWeb.{LivePage, Parts}

  @turn_days 90
  @label_w 280
  @plot_w 700
  @row_h 24

  @impl Phoenix.LiveView
  def mount(_params, _session, socket),
    do: {:ok, socket |> LivePage.watch(["openspec.change"]) |> load()}

  @impl Phoenix.LiveView
  def handle_info(message, socket) do
    case LivePage.message(message, socket) do
      {:reload, socket} -> {:noreply, load(socket)}
      {:wait, socket} -> {:noreply, socket}
    end
  end

  defp load(socket) do
    actor = socket.assigns.current_user
    scope = socket.assigns.project
    now = DateTime.utc_now()
    states = Reads.states(["openspec.change" | Work.kinds()], actor)
    changes = for %{subject_kind: "openspec.change"} = s <- states, scoped?(s, scope), do: s
    turns = Reads.events(["loop_turn"], @turn_days * 86_400, scope)
    stale = Application.get_env(:lagrange_console, :stale_days, 7)

    assign(socket,
      now: now,
      repos: Schedule.build(changes, turns, now, stale_days: stale),
      projects: Work.projects(states)
    )
  end

  defp scoped?(_state, nil), do: true
  defp scoped?(state, scope), do: String.starts_with?(state.subject_key, scope <> "/")

  defp iso(nil), do: nil
  defp iso(at), do: DateTime.to_iso8601(at)

  defp bounds(repo, now) do
    times = Enum.flat_map(repo.rows, &[&1.start, &1.end]) |> Enum.reject(&is_nil/1)
    lo = Enum.min([now | times], DateTime)
    hi = Enum.max([now | times], DateTime)
    {lo, max(DateTime.diff(hi, lo), 1)}
  end

  defp x(nil, _bounds), do: nil

  defp x(at, {lo, span}),
    do: Float.round(@label_w + DateTime.diff(at, lo) * @plot_w / span, 1)

  defp schedule(repo, now) do
    bounds = bounds(repo, now)
    index = repo.rows |> Enum.with_index() |> Map.new(fn {row, i} -> {row.name, i} end)

    bars =
      for {row, i} <- Enum.with_index(repo.rows) do
        start = x(row.start, bounds) || @label_w
        stop = x(row.end, bounds) || start + 2
        now_x = x(now, bounds)

        %{
          row: row,
          y: i * @row_h + 6,
          start: start,
          stop: max(stop, start + 2),
          now: now_x,
          kind: kind(row)
        }
      end

    links =
      for link <- repo.links,
          from <- [Enum.find(bars, &(&1.row.name == link.from))],
          to <- [Enum.find(bars, &(&1.row.name == link.to))],
          from && to do
        y1 = index[link.from] * @row_h + 12
        y2 = index[link.to] * @row_h + 12
        x1 = from.stop - 3
        %{link: link, points: "#{x1},#{y1 + 6} #{x1},#{y2} #{to.start},#{y2}"}
      end

    %{
      bars: bars,
      links: links,
      height: max(length(repo.rows), 1) * @row_h + 8,
      now: x(now, bounds)
    }
  end

  defp kind(row) do
    cond do
      Schedule.done?(row.status) -> "done"
      row.status == "in-progress" -> "running"
      row.status == "draft" -> "draft"
      true -> "approved"
    end
  end

  defp points(repos) do
    for repo <- repos,
        row <- repo.rows,
        row.estimate > 0,
        value <- [projected_value(row)],
        is_number(value) and value > 0,
        do: %{
          name: row.name,
          estimate: row.estimate,
          value: value,
          done?: Schedule.done?(row.status)
        }
  end

  defp projected_value(row) do
    cond do
      Schedule.done?(row.status) -> row.spent
      row.status == "in-progress" -> row.projected
      true -> nil
    end
  end

  defp log_x(v, {lo, hi}), do: Float.round(40 + (:math.log10(v) - lo) / (hi - lo) * 340, 1)
  defp log_y(v, {lo, hi}), do: Float.round(230 - (:math.log10(v) - lo) / (hi - lo) * 210, 1)

  defp scale(points) do
    values = Enum.flat_map(points, &[&1.estimate, &1.value])
    lo = :math.log10(Enum.min(values, fn -> 1000 end)) - 0.1
    hi = :math.log10(Enum.max(values, fn -> 100_000 end)) + 0.1
    {lo, if(hi - lo < 0.5, do: lo + 0.5, else: hi)}
  end

  defp days(row), do: Float.round(row.days, 1)

  defp ratio(nil), do: "-"
  defp ratio(r), do: "×#{:erlang.float_to_binary(r / 1, decimals: 2)}"

  defp pace(nil), do: "no pace measured"
  defp pace(p), do: "#{Parts.tokens(p)} tokens a change-day"

  @impl Phoenix.LiveView
  def render(assigns) do
    points = points(assigns.repos)

    assigns =
      assign(assigns,
        points: points,
        scale: scale(points),
        schedules: Map.new(assigns.repos, &{&1.repo, schedule(&1, assigns.now)})
      )

    ~H"""
    <Layouts.app page="Changes" path="/changes" project={@project} projects={@projects}>
      <div :for={repo <- @repos} class="kpis" data-repo={repo.repo}>
        <div class="kpi"><div class="l">{repo.repo}</div><div class="v">{length(repo.rows)}</div><div class="s">changes</div></div>
        <div :for={{status, n} <- Enum.sort(repo.counts)} class="kpi" data-status={status}>
          <div class="l">{status}</div><div class="v">{n}</div>
        </div>
        <div class="kpi"><div class="l">Tasks</div><div class="v">{repo.ticked} / {repo.total}</div></div>
        <div class={["kpi", repo.ratio > 1.25 && "warn"]}><div class="l">Actual / estimate</div><div class="v">{ratio(repo.ratio)}</div><div class="s">{pace(repo.pace)}</div></div>
        <div class="kpi"><div class="l">Last forecast end</div><div class="v">{Parts.day(repo.last_end)}</div></div>
      </div>

      <div class="panel">
        <div class="ph">
          <h2>Schedule</h2>
          <span class="sub">bars by forecast date; red is each repository's critical path, the chain that sets its last end</span>
          <div class="spacer"></div>
          <div class="legend"><span><i class="done"></i>done</span><span><i class="running"></i>in progress</span><span><i class="eta"></i>forecast</span><span><i class="approved"></i>approved</span><span><i class="draft"></i>draft</span></div>
        </div>
        <p class="explain">Tokens left are the estimate times the repository's measured actual to estimate, less the tokens spent; days left are tokens left divided by its tokens per change per day over the last 14 days. A change not started starts when the last change it depends on ends.</p>
        <div :for={repo <- @repos} class="sched" data-schedule={repo.repo}>
          <h3>{repo.repo}</h3>
          <svg viewBox={"0 0 1000 #{@schedules[repo.repo].height}"} role="img" aria-label={"schedule of #{repo.repo}"}>
            <line :if={@schedules[repo.repo].now} x1={@schedules[repo.repo].now} x2={@schedules[repo.repo].now} y1="0" y2={@schedules[repo.repo].height} class="now" />
            <polyline :for={l <- @schedules[repo.repo].links} points={l.points} class={["link", l.link.critical? && "crit"]} data-link={"#{l.link.from}>#{l.link.to}"} data-critical={l.link.critical? && "true"} />
            <g :for={b <- @schedules[repo.repo].bars} data-bar={b.row.name} class={["bar", b.kind, b.row.critical? && "crit", b.row.waiting? && "waits"]}>
              <text x="4" y={b.y + 12}>{b.row.name}</text>
              <%= if b.kind == "running" and b.now do %>
                <rect x={b.start} y={b.y} width={max(b.now - b.start, 2)} height="14" rx="2" class="spent" />
                <rect x={b.now} y={b.y} width={max(b.stop - b.now, 2)} height="14" rx="2" class="eta" />
              <% else %>
                <rect x={b.start} y={b.y} width={b.stop - b.start} height="14" rx="2" />
              <% end %>
            </g>
          </svg>
        </div>
        <p :if={@repos == []} class="muted">No change reported.</p>
      </div>

      <div class="panel" id="estimate-actual">
        <div class="ph"><h2>Estimate against actual</h2><span class="sub">finished changes filled, running ones projected and hollow; the line is equal</span></div>
        <svg viewBox="0 0 400 260" role="img" aria-label="estimate against actual tokens">
          <line x1={log_x(:math.pow(10, elem(@scale, 0)), @scale)} y1={log_y(:math.pow(10, elem(@scale, 0)), @scale)} x2={log_x(:math.pow(10, elem(@scale, 1)), @scale)} y2={log_y(:math.pow(10, elem(@scale, 1)), @scale)} class="equal" />
          <circle :for={p <- @points} cx={log_x(p.estimate, @scale)} cy={log_y(p.value, @scale)} r="5" class={[if(p.done?, do: "done", else: "running")]} data-point={p.name}>
            <title>{p.name}: estimate {Parts.tokens(p.estimate)}, {if p.done?, do: "actual", else: "projected"} {Parts.tokens(p.value)}</title>
          </circle>
          <text x="210" y="255" class="axis">estimate, tokens (log)</text>
          <text x="4" y="12" class="axis">actual, tokens (log)</text>
        </svg>
        <p :if={@points == []} class="muted">No change has spent tokens yet.</p>
      </div>

      <div class="panel" id="changes">
        <div class="ph"><h2>All changes</h2><span class="sub">actual to estimate of a running change compares tokens spent with the share of tasks done</span></div>
        <div class="tbl">
          <table class="t">
            <thead>
              <tr><th>Change</th><th>Repo</th><th>Level</th><th>Status</th><th>Approved by</th><th>Tasks</th><th class="num">Estimate</th><th class="num">Actual</th><th class="num">Act/Est</th><th class="num">Forecast end</th><th>Depends on</th><th class="num">Days</th></tr>
            </thead>
            <tbody>
              <%= for repo <- @repos, row <- repo.rows do %>
                <tr data-change={row.name} data-repo={row.repo} data-start={iso(row.start)} data-end={iso(row.end)} data-critical={row.critical? && "true"}>
                  <td><code>{row.name}</code></td>
                  <td>{row.repo}</td>
                  <td>{row.level}</td>
                  <td>
                    <span class={["status", "s-#{row.status}"]}>{row.status}</span>
                    <span :if={row.waiting?} class="mark waiting">waiting on <span :for={b <- row.blockers} data-blocker>{b}</span></span>
                    <span :if={row.ready?} class="mark ready">ready</span>
                    <span :if={row.stale?} class="mark stale">stale</span>
                  </td>
                  <td class="approved-by">{row.approved_by || "-"}</td>
                  <td class="tasks">{row.ticked} / {row.total}</td>
                  <td class="num estimate">{Parts.tokens(row.estimate)}</td>
                  <td class="num spent">{Parts.tokens(row.spent)}</td>
                  <td class="num">{ratio(row.actual_ratio)}</td>
                  <td class="num">{Parts.day(row.end)}</td>
                  <td class="muted">{Enum.join(row.deps_open, ", ")}</td>
                  <td class="num">{days(row)}</td>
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
