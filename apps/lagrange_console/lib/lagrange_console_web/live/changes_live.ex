defmodule LagrangeConsoleWeb.ChangesLive do
  @moduledoc """
  Changes (`monitoring-console/FR-003`): each repository's changes counted
  by status, their schedule with dependency links and critical path, the
  estimate against actual tokens, and every change with its forecast.
  """
  use LagrangeConsoleWeb, :live_view

  alias LagrangeConsole.{Reads, Schedule, Work}
  alias LagrangeConsoleWeb.{Chart, LivePage, Parts}

  @turn_days 90
  @row_h 26
  @shown 18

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
    scope = socket.assigns.project
    now = DateTime.utc_now()
    states = Reads.states(["openspec.change" | Work.kinds()])
    changes = for %{subject_kind: "openspec.change"} = s <- states, scoped?(s, scope), do: s
    turns = Reads.events(["loop_turn"], @turn_days * 86_400, scope)
    stale = Application.get_env(:lagrange_console, :stale_days, 7)

    assign(socket,
      now: now,
      repos: Schedule.build(changes, turns, now, stale_days: stale),
      projects: Work.projects(states, socket.assigns.seen)
    )
  end

  defp scoped?(_state, nil), do: true
  defp scoped?(state, scope), do: String.starts_with?(state.subject_key, scope <> "/")

  defp iso(nil), do: nil
  defp iso(at), do: DateTime.to_iso8601(at)

  defp ms(at), do: DateTime.to_unix(at, :millisecond)

  defp gantt(repo, now) do
    times = repo.rows |> Enum.flat_map(&[&1.start, &1.end]) |> Enum.reject(&is_nil/1)
    lo = Enum.min([now | times], DateTime)

    %{
      kind: "gantt",
      now: ms(now),
      shown: @shown,
      rows:
        for row <- repo.rows do
          start = row.start || lo

          %{
            name: row.name,
            start: ms(start),
            end: ms(row.end || start),
            kind: kind(row),
            critical: row.critical?,
            waiting: row.waiting?
          }
        end,
      links: for(l <- repo.links, do: %{from: l.from, to: l.to, critical: l.critical?})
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
          done: Schedule.done?(row.status)
        }
  end

  defp projected_value(row) do
    cond do
      Schedule.done?(row.status) -> row.spent
      row.status == "in-progress" -> row.projected
      true -> nil
    end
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
        row_h: @row_h,
        shown: @shown,
        gantts: Map.new(assigns.repos, &{&1.repo, gantt(&1, assigns.now)})
      )

    ~H"""
    <Layouts.app
      locale={@locale}
      address={@locale_address}
      page="Changes"
      path="/changes"
      project={@project}
      projects={@projects}
    >
      <div :for={repo <- @repos} class="kpis" data-repo={repo.repo}>
        <div class="kpi">
          <div class="l">{repo.repo}</div><div class="v">{length(repo.rows)}</div><div class="s">
            changes
          </div>
        </div>
        <div :for={{status, n} <- Enum.sort(repo.counts)} class="kpi" data-status={status}>
          <div class="l">{status}</div><div class="v">{n}</div>
        </div>
        <div class="kpi">
          <div class="l">Tasks</div><div class="v">{repo.ticked} / {repo.total}</div>
        </div>
        <div class={["kpi", repo.ratio > 1.25 && "warn"]}>
          <div class="l">Actual / estimate</div><div class="v">{ratio(repo.ratio)}</div><div class="s">
            {pace(repo.pace)}
          </div>
        </div>
        <div class="kpi">
          <div class="l">Last forecast end</div><div class="v">{Parts.day(repo.last_end)}</div>
        </div>
      </div>

      <div class="panel">
        <div class="ph">
          <h2>Schedule</h2>
          <span class="sub">bars by forecast date; red is each repository's critical path, the chain that sets its last end</span>
          <div class="spacer"></div>
          <div class="legend">
            <span><i class="done"></i>done</span><span><i class="running"></i>in progress</span><span><i class="eta"></i>forecast</span><span><i class="approved"></i>approved</span><span><i class="draft"></i>draft</span>
          </div>
        </div>
        <p class="explain">
          Tokens left are the estimate times the repository's measured actual to estimate, less the tokens spent; days left are tokens left divided by its tokens per change per day over the last 14 days. A change not started starts when the last change it depends on ends.
        </p>
        <div :for={repo <- @repos} class="sched" data-schedule={repo.repo}>
          <h3>{repo.repo}</h3>
          <Chart.plot
            id={"schedule-#{repo.repo}"}
            class="chart gantt"
            plot={@gantts[repo.repo]}
            style={"height:#{min(max(length(repo.rows), 1), @shown) * @row_h + 40}px"}
            role="img"
            aria-label={"schedule of #{repo.repo}"}
          />
          <ul class="links" aria-label={"dependencies of #{repo.repo}"}>
            <li
              :for={l <- repo.links}
              class={l.critical? && "crit"}
              data-link={"#{l.from}>#{l.to}"}
              data-critical={l.critical? && "true"}
            >
              {l.from} → {l.to}
            </li>
          </ul>
        </div>
        <p :if={@repos == []} class="muted">No change reported.</p>
      </div>

      <div class="panel" id="estimate-actual">
        <div class="ph">
          <h2>Estimate against actual</h2><span class="sub">finished changes filled, running ones projected and hollow; the line is equal</span>
        </div>
        <%= if @points == [] do %>
          <p class="empty">No change has spent tokens yet.</p>
        <% else %>
          <Chart.plot
            id="estimate-scatter"
            class="chart"
            plot={%{kind: "scatter", points: @points}}
            role="img"
            aria-label="estimate against actual tokens"
          />
        <% end %>
      </div>

      <div class="panel" id="changes">
        <div class="ph">
          <h2>All changes</h2><span class="sub">actual to estimate of a running change compares tokens spent with the share of tasks done</span>
        </div>
        <div class="tbl">
          <table class="t">
            <thead>
              <tr>
                <th>Change</th><th>Repo</th><th>Level</th><th>Status</th><th>Approved by</th><th>
                  Tasks
                </th><th class="num">Estimate</th><th class="num">Actual</th><th class="num">
                  Act/Est
                </th><th class="num">Forecast end</th><th>Depends on</th><th class="num">Days</th>
              </tr>
            </thead>
            <tbody>
              <%= for repo <- @repos, row <- repo.rows do %>
                <tr
                  data-change={row.name}
                  data-repo={row.repo}
                  data-start={iso(row.start)}
                  data-end={iso(row.end)}
                  data-critical={row.critical? && "true"}
                >
                  <td><code>{row.name}</code></td>
                  <td>{row.repo}</td>
                  <td>{row.level}</td>
                  <td>
                    <span class={["status", "s-#{row.status}"]}>{row.status}</span>
                    <span :if={row.waiting?} class="mark waiting">waiting on
                    <span :for={b <- row.blockers} data-blocker>{b}</span></span>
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
