defmodule LagrangeConsoleWeb.ChangesLive do
  @moduledoc """
  Changes (`monitoring-console/FR-003`): each repository's changes counted
  by status, their schedule with dependency links and critical path, the
  estimate against actual tokens, and every change with its forecast.
  """
  use LagrangeConsoleWeb, :live_view

  alias LagrangeConsole.{Reads, Schedule, Work}
  alias LagrangeConsoleWeb.{Chart, LivePage}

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

  defp days(row), do: Format.decimal(row.days, 1)

  defp ratio(nil), do: "-"
  defp ratio(r), do: "×" <> Format.decimal(r, 2)

  defp pace(nil), do: gettext("no pace measured")

  defp pace(p),
    do:
      ngettext("%{amount} token a change-day", "%{amount} tokens a change-day", round(p),
        amount: Format.tokens(p)
      )

  defp status("draft"), do: gettext("draft")
  defp status("approved"), do: gettext("approved")
  defp status("in-progress"), do: gettext("in-progress")
  defp status("verified"), do: gettext("verified")
  defp status("archived"), do: gettext("archived")
  defp status("done"), do: gettext("done")
  defp status(other), do: other

  defp approver(nil), do: "-"
  defp approver("orchestrator"), do: gettext("orchestrator")
  defp approver("person"), do: gettext("person")
  defp approver(other), do: other

  defp level("platform"), do: gettext("platform")
  defp level("product"), do: gettext("product")
  defp level("process"), do: gettext("process")
  defp level(other), do: other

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
      <:lead>
        {gettext(
          "Every planned improvement of the product, its state and when it is forecast to be finished. The forecast compares what each improvement has cost so far with its estimate, so a plan that runs over shows early."
        )}
      </:lead>
      <div :for={repo <- @repos} class="kpis" data-repo={repo.repo}>
        <div class="kpi">
          <div class="l">{repo.repo}</div><div class="v">{length(repo.rows)}</div><div class="s">
            {ngettext("change", "changes", length(repo.rows))}
          </div>
          <p class="hint">{gettext("How many planned improvements this project has.")}</p>
        </div>
        <div :for={{status, n} <- Enum.sort(repo.counts)} class="kpi" data-status={status}>
          <div class="l">{status(status)}</div><div class="v">{n}</div>
          <p class="hint">{gettext("How many improvements are in this state.")}</p>
        </div>
        <div class="kpi">
          <div class="l">{gettext("Tasks")}</div><div class="v">{repo.ticked} / {repo.total}</div>
          <p class="hint">
            {gettext("How many tasks are done, out of all tasks of the planned improvements.")}
          </p>
        </div>
        <div class={["kpi", repo.ratio > 1.25 && "warn"]}>
          <div class="l">{gettext("Actual / estimate")}</div><div class="v">{ratio(repo.ratio)}</div><div class="s">
            {pace(repo.pace)}
          </div>
          <p class="hint">
            {gettext("How the real cost compares with the estimate; above ×1.25 the plan runs over.")}
          </p>
        </div>
        <div class="kpi">
          <div class="l">{gettext("Last forecast end")}</div><div class="v">
            {Format.day(repo.last_end)}
          </div>
          <p class="hint">
            {gettext("When the last planned improvement of this project is forecast to be finished.")}
          </p>
        </div>
      </div>

      <div class="panel chart-panel" id="schedule">
        <div class="ph">
          <h2>{gettext("Schedule")}</h2>
          <span class="sub">
            {gettext(
              "bars by forecast date; red is each repository's critical path, the chain that sets its last end"
            )}
          </span>
          <div class="spacer"></div>
          <div class="legend">
            <span><i class="done"></i>{gettext("done")}</span><span><i class="running"></i>{gettext(
              "in progress"
            )}</span><span><i class="eta"></i>{gettext("forecast")}</span><span><i class="approved"></i>{gettext(
              "approved"
            )}</span><span><i class="draft"></i>{gettext("draft")}</span>
          </div>
        </div>
        <p class="explain">
          {gettext(
            "The forecast takes each improvement's estimate, corrects it by how far this project's estimates have been off so far, and subtracts what is already spent. The work left is turned into days at the project's pace of the last 14 days. An improvement that waits for others starts when the last of them ends."
          )}
        </p>
        <p class="hint">
          {gettext(
            "When each planned improvement is forecast to start and end, and which ones hold up the rest."
          )}
        </p>
        <div :for={repo <- @repos} class="sched" data-schedule={repo.repo}>
          <h3>{repo.repo}</h3>
          <Chart.plot
            id={"schedule-#{repo.repo}"}
            class="chart gantt"
            plot={@gantts[repo.repo]}
            style={"height:#{min(max(length(repo.rows), 1), @shown) * @row_h + 40}px"}
            role="img"
            aria-label={gettext("schedule of %{repo}", repo: repo.repo)}
          />
          <ul class="links" aria-label={gettext("dependencies of %{repo}", repo: repo.repo)}>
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
        <p :if={@repos == []} class="muted">
          {gettext(
            "No improvement has been reported yet. The plan appears here once the projects send it."
          )}
        </p>
      </div>

      <div class="panel chart-panel" id="estimate-actual">
        <div class="ph">
          <h2>{gettext("Estimate against actual")}</h2><span class="sub">
            {gettext("finished changes filled, running ones projected and hollow; the line is equal")}
          </span>
          <p class="hint">
            {gettext(
              "Each dot compares what an improvement was estimated to cost with what it really cost."
            )}
          </p>
        </div>
        <%= if @points == [] do %>
          <p class="empty">
            {gettext(
              "No improvement has used AI work yet, so estimates cannot be compared with actual cost."
            )}
          </p>
        <% else %>
          <Chart.plot
            id="estimate-scatter"
            class="chart"
            plot={%{kind: "scatter", points: @points}}
            role="img"
            aria-label={gettext("estimate against actual tokens")}
          />
        <% end %>
      </div>

      <div class="panel" id="changes">
        <div class="ph">
          <h2>{gettext("All changes")}</h2><span class="sub">
            {gettext(
              "actual to estimate of a running change compares tokens spent with the share of tasks done"
            )}
          </span>
        </div>
        <div class="tbl">
          <table class="t">
            <thead>
              <tr>
                <th>{gettext("Change")}</th>
                <th>{gettext("Repo")}</th>
                <th>{gettext("Level")}</th>
                <th>{gettext("Status")}</th>
                <th>{gettext("Approved by")}</th>
                <th>{gettext("Tasks")}</th>
                <th class="num">{gettext("Estimate")}</th>
                <th class="num">{gettext("Actual")}</th>
                <th class="num">{gettext("Act/Est")}</th>
                <th class="num">{gettext("Forecast end")}</th>
                <th>{gettext("Depends on")}</th>
                <th class="num">{gettext("Days")}</th>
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
                  <td>{level(row.level)}</td>
                  <td>
                    <span class={["status", "s-#{row.status}"]}>{status(row.status)}</span>
                    <span :if={row.waiting?} class="mark waiting">{gettext("waiting on")}
                    <span :for={b <- row.blockers} data-blocker>{b}</span></span>
                    <span :if={row.ready?} class="mark ready">{gettext("ready")}</span>
                    <span :if={row.stale?} class="mark stale">{gettext("stale")}</span>
                  </td>
                  <td class="approved-by">{approver(row.approved_by)}</td>
                  <td class="tasks">{row.ticked} / {row.total}</td>
                  <td class="num estimate">{Format.tokens(row.estimate)}</td>
                  <td class="num spent">{Format.tokens(row.spent)}</td>
                  <td class="num">{ratio(row.actual_ratio)}</td>
                  <td class="num">{Format.day(row.end)}</td>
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
