defmodule LagrangeConsoleWeb.ChangesLive do
  @moduledoc """
  Changes (`monitoring-console/FR-003`): the changes counted by status, their
  roadmap with dependency links and critical path, how they flowed between
  statuses, the estimate against actual tokens, and every change with its
  forecast in pages of 10.
  """
  use LagrangeConsoleWeb, :live_view

  alias LagrangeConsole.{Reads, Schedule, Work}
  alias LagrangeConsoleWeb.{Chart, LivePage, Parts}

  @turn_days 90
  @per_page 10

  @impl Phoenix.LiveView
  def mount(_params, _session, socket),
    do: {:ok, LivePage.watch(socket, ["openspec.change"])}

  @impl Phoenix.LiveView
  def handle_params(params, _uri, socket),
    do: {:noreply, socket |> assign(page: page(params["page"])) |> load()}

  @impl Phoenix.LiveView
  def handle_event("go", %{"page" => page}, socket),
    do: {:noreply, push_patch(socket, to: href(page(page)))}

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

    changes =
      for %{subject_kind: "openspec.change"} = s <- states, scoped?(s.subject_key, scope), do: s

    turns = Reads.events(["loop_turn"], @turn_days * 86_400, scope)
    stale = Application.get_env(:lagrange_console, :stale_days, 7)
    repos = Schedule.build(changes, turns, now, stale_days: stale)
    rows = Enum.flat_map(repos, & &1.rows)
    sorted = Enum.sort_by(rows, &{&1.end == nil, unix(&1.end)})
    pages = max(ceil(length(sorted) / @per_page), 1)
    page = min(socket.assigns.page, pages)
    moves = Reads.changes(["openspec.change"], DateTime.add(now, -socket.assigns.range))

    assign(socket,
      kpis: kpis(rows),
      paces: paces(repos),
      road: road(repos, scope, now, flow(moves, rows, scope)),
      est_act: est_act(rows),
      shown: Enum.slice(sorted, (page - 1) * @per_page, @per_page),
      total: length(sorted),
      page: page,
      pages: pages,
      projects: Work.projects(states, socket.assigns.seen)
    )
  end

  defp scoped?(_key, nil), do: true
  defp scoped?(key, scope), do: String.starts_with?(key, scope <> "/")

  defp kpis(rows) do
    n = fn status -> Enum.count(rows, &(&1.status == status)) end
    done = Enum.filter(rows, &Schedule.done?(&1.status))
    measured = Enum.filter(done, &(&1.spent > 0 and &1.estimate > 0))
    estimate = Enum.sum(Enum.map(measured, & &1.estimate))
    open = Enum.reject(rows, &Schedule.done?(&1.status))
    ticked = Enum.sum(Enum.map(rows, & &1.ticked))
    total = Enum.sum(Enum.map(rows, & &1.total))

    %{
      draft: n.("draft"),
      approved: n.("approved"),
      running: n.("in-progress"),
      done: length(done),
      verified: n.("verified"),
      archived: n.("archived"),
      ticked: ticked,
      total: total,
      share: if(total > 0, do: ticked / total),
      ratio: if(estimate > 0, do: Enum.sum(Enum.map(measured, & &1.spent)) / estimate),
      last:
        open |> Enum.map(& &1.end) |> Enum.reject(&is_nil/1) |> Enum.max(DateTime, fn -> nil end),
      open: length(open)
    }
  end

  defp paces(repos) do
    Enum.map_join(repos, ", ", fn repo ->
      if repo.pace,
        do:
          gettext("%{repo} ×%{ratio} at %{pace}k a day",
            repo: repo.repo,
            ratio: Format.decimal(repo.ratio, 2),
            pace: k(repo.pace)
          ),
        else:
          gettext("%{repo} ×%{ratio}, no pace measured",
            repo: repo.repo,
            ratio: Format.decimal(repo.ratio, 2)
          )
    end)
  end

  defp road(repos, scope, now, flow) do
    rows =
      Enum.flat_map(repos, fn repo ->
        heads = if scope == nil, do: [%{head: repo.repo}], else: []
        heads ++ Enum.map(repo.rows, &{repo, &1})
      end)

    index = for {{_repo, row}, i} <- Enum.with_index(rows), into: %{}, do: {row.name, i}

    links =
      for repo <- repos,
          l <- repo.links,
          from = Enum.find(repo.rows, &(&1.name == l.from)),
          to = Enum.find(repo.rows, &(&1.name == l.to)),
          do: [
            index[l.from],
            ms(from.end || from.start || now),
            index[l.to],
            ms(to.start || now),
            if(l.critical?, do: 1, else: 0)
          ]

    %{
      kind: "road",
      views: ["schedule", "flow"],
      now: ms(now),
      rows:
        Enum.map(rows, fn
          %{head: _} = head -> head
          {repo, row} -> bar(repo, row, now)
        end),
      links: links,
      flow: flow
    }
  end

  defp bar(repo, row, now) do
    start = row.start || now

    %{
      name: row.name,
      start: ms(start),
      end: ms(row.end || start),
      kind: kind(row),
      critical: row.critical?,
      waiting: row.waiting?,
      text: "#{row.ticked}/#{row.total} · " <> spent_text(row),
      tip: tip(repo, row)
    }
  end

  defp spent_text(row) do
    cond do
      Schedule.done?(row.status) and row.estimate > 0 ->
        gettext("%{spent}k, ×%{ratio} of estimate",
          spent: k(row.spent),
          ratio: Format.decimal(row.spent / row.estimate, 2)
        )

      Schedule.done?(row.status) ->
        gettext("%{spent}k", spent: k(row.spent))

      row.spent > 0 ->
        gettext("%{spent}k of ~%{projected}k", spent: k(row.spent), projected: k(row.projected))

      true ->
        gettext("~%{projected}k", projected: k(row.projected))
    end
  end

  defp tip(repo, row) do
    head =
      Enum.join([row.repo, level(row.level), status(row.status)], " · ") <>
        if(row.critical?, do: " · " <> gettext("critical path"), else: "")

    cost =
      gettext("tasks %{done} of %{total} · estimate %{estimate}k · actual %{actual}k",
        done: row.ticked,
        total: row.total,
        estimate: k(row.estimate),
        actual: k(row.spent)
      ) <>
        if(row.actual_ratio,
          do:
            " · " <>
              gettext("actual/estimate %{ratio}", ratio: Format.decimal(row.actual_ratio, 2)),
          else: ""
        )

    dates =
      cond do
        Schedule.done?(row.status) ->
          "#{Format.day(row.start)} → #{Format.day(row.end)}"

        repo.pace ->
          gettext("forecast %{start} → %{end} · %{left}k tokens left at %{pace}k a day",
            start: Format.day(row.start),
            end: Format.day(row.end),
            left: k(max(row.projected - row.spent, 0)),
            pace: k(repo.pace)
          )

        true ->
          gettext("forecast from %{start} · no pace measured", start: Format.day(row.start))
      end

    [
      head,
      cost,
      dates,
      row.waiting? && gettext("waits on an unfinished change"),
      row.depends_on != [] &&
        gettext("depends on: %{names}", names: Enum.join(row.depends_on, ", "))
    ]
    |> Enum.filter(&is_binary/1)
    |> Enum.join("\n")
  end

  defp flow(moves, rows, scope) do
    nodes = [
      {"drafted", gettext("drafted")},
      {"approved", gettext("approved")},
      {"dropped", gettext("dropped")},
      {"running", gettext("in progress")},
      {"waiting", gettext("waiting to start")},
      {"verified", gettext("verified")},
      {"back", gettext("sent back")},
      {"archived", gettext("archived")}
    ]

    steps =
      for m <- moves,
          scoped?(m.subject_key, scope),
          step = step((m.from || %{})["status"], (m.to || %{})["status"]),
          step != nil,
          do: step

    counts =
      steps
      |> Enum.frequencies()
      |> Map.put({"approved", "waiting"}, Enum.count(rows, &(&1.status == "approved")))

    name = Map.new(nodes)

    links =
      for {{from, to}, v} <- Enum.sort(counts), v > 0, do: [name[from], name[to], v]

    used = links |> Enum.flat_map(&Enum.take(&1, 2)) |> MapSet.new()
    %{nodes: for({_key, n} <- nodes, MapSet.member?(used, n), do: n), links: links}
  end

  defp step(from, "approved") when from in [nil, "draft"], do: {"drafted", "approved"}
  defp step("draft", to) when to in ~w(dropped rejected withdrawn), do: {"drafted", "dropped"}
  defp step("approved", "in-progress"), do: {"approved", "running"}
  defp step("in-progress", "verified"), do: {"running", "verified"}

  defp step(from, to) when from in ~w(in-progress verified) and to in ~w(draft approved),
    do: {"running", "back"}

  defp step("verified", "archived"), do: {"verified", "archived"}
  defp step(_from, _to), do: nil

  defp est_act(rows) do
    points =
      for row <- rows,
          row.estimate > 0,
          value = projected_value(row),
          is_number(value) and value > 0 do
        done = Schedule.done?(row.status)

        %{
          name: row.name,
          est: k(row.estimate),
          val: k(value),
          done: done,
          tasks: row.total,
          ratio: Float.round(value / row.estimate, 2),
          tip:
            gettext("estimate %{estimate}k · %{what} %{value}k · ×%{ratio}",
              estimate: k(row.estimate),
              what: if(done, do: gettext("actual"), else: gettext("projected")),
              value: k(value),
              ratio: Format.decimal(value / row.estimate, 2)
            )
        }
      end

    bars = Enum.sort_by(points, & &1.ratio, :desc)

    %{
      kind: "estAct",
      views: ["scatter", "bar"],
      points: Enum.map(points, &Map.delete(&1, :ratio)),
      bar: %{names: Enum.map(bars, & &1.name), vals: Enum.map(bars, & &1.ratio)}
    }
  end

  defp projected_value(row) do
    cond do
      Schedule.done?(row.status) -> row.spent
      row.status == "in-progress" -> row.projected
      true -> nil
    end
  end

  defp kind(row) do
    cond do
      Schedule.done?(row.status) -> "done"
      row.status == "in-progress" -> "running"
      row.status == "draft" -> "draft"
      true -> "approved"
    end
  end

  defp k(nil), do: 0
  defp k(tokens), do: round(tokens / 1000)

  defp ms(at), do: DateTime.to_unix(at, :millisecond)

  defp unix(nil), do: 0
  defp unix(at), do: DateTime.to_unix(at)

  defp iso(nil), do: nil
  defp iso(at), do: DateTime.to_iso8601(at)

  defp page(nil), do: 1

  defp page(text) do
    case Integer.parse(to_string(text)) do
      {n, ""} when n > 0 -> n
      _ -> 1
    end
  end

  defp href(1), do: "/changes"
  defp href(n), do: "/changes?page=#{n}"

  defp ratio(nil), do: "–"
  defp ratio(r), do: "×" <> Format.decimal(r, 2)

  defp ratio_class(nil), do: nil
  defp ratio_class(r) when r > 1.25, do: "hi"
  defp ratio_class(r) when r < 0.9, do: "lo"
  defp ratio_class(_r), do: nil

  defp share(_ticked, 0), do: 0
  defp share(ticked, total), do: min(round(ticked / total * 100), 100)

  defp status("draft"), do: gettext("draft")
  defp status("approved"), do: gettext("approved")
  defp status("in-progress"), do: gettext("in-progress")
  defp status("verified"), do: gettext("verified")
  defp status("archived"), do: gettext("archived")
  defp status(other), do: other

  defp approver(nil), do: "–"
  defp approver("orchestrator"), do: gettext("orchestrator")
  defp approver("person"), do: gettext("person")
  defp approver(other), do: other

  defp level(nil), do: "–"
  defp level("platform"), do: gettext("platform")
  defp level("product"), do: gettext("product")
  defp level("process"), do: gettext("process")
  defp level(other), do: other

  @impl Phoenix.LiveView
  def render(assigns) do
    ~H"""
    <Layouts.app
      locale={@locale}
      address={@locale_address}
      page="Changes"
      path="/changes"
      project={@project}
      projects={@projects}
      range={@range}
    >
      <div class="kpis" id="change-kpis">
        <div class="kpi" data-status="draft">
          <div class="l">
            {gettext("Draft")}
            <Parts.tip text={
              gettext("Changes written down but not approved yet; no work starts on them.")
            } />
          </div>
          <div class="v">{@kpis.draft}</div>
          <div class="s">{gettext("not approved")}</div>
        </div>
        <div class="kpi" data-status="approved">
          <div class="l">
            {gettext("Approved")}
            <Parts.tip text={gettext("Changes approved and waiting for the loop to start them.")} />
          </div>
          <div class="v">{@kpis.approved}</div>
          <div class="s">{gettext("waiting to start")}</div>
        </div>
        <div class="kpi" data-status="in-progress">
          <div class="l">
            {gettext("In progress")}
            <Parts.tip text={gettext("Changes whose tasks are being worked on now.")} />
          </div>
          <div class="v">{@kpis.running}</div>
          <div class="s">{gettext("tasks running")}</div>
        </div>
        <div class="kpi ok" data-status="done">
          <div class="l">
            {gettext("Done")}
            <Parts.tip text={
              gettext(
                "Finished changes: verified ones passed their checks, archived ones are folded into the specs."
              )
            } />
          </div>
          <div class="v">{@kpis.done}</div>
          <div class="s">
            {gettext("%{verified} verified · %{archived} archived",
              verified: @kpis.verified,
              archived: @kpis.archived
            )}
          </div>
        </div>
        <div class="kpi" data-kpi="tasks">
          <div class="l">
            {gettext("Tasks")}
            <Parts.tip text={gettext("How many tasks are done, out of all tasks of these changes.")} />
          </div>
          <div class="v">{@kpis.ticked} / {@kpis.total}</div>
          <div class="s">{gettext("%{share} done", share: Format.percent(@kpis.share))}</div>
        </div>
        <div class={["kpi", @kpis.ratio && @kpis.ratio > 1.25 && "warn"]} data-kpi="ratio">
          <div class="l">
            {gettext("Actual / estimate")}
            <Parts.tip text={
              gettext(
                "Tokens the finished changes cost against their estimate; above ×1.25 the plans run over, and the forecast corrects for it."
              )
            } />
          </div>
          <div class="v">{ratio(@kpis.ratio)}</div>
          <div class="s">{gettext("tokens of finished changes")}</div>
        </div>
        <div class="kpi" data-kpi="last-end">
          <div class="l">
            {gettext("Last forecast end")}
            <Parts.tip text={gettext("When the last unfinished change is forecast to be finished.")} />
          </div>
          <div class="v">{Format.day(@kpis.last)}</div>
          <div class="s">
            {ngettext("%{count} open change", "%{count} open changes", @kpis.open)}
          </div>
        </div>
      </div>

      <Chart.panel
        id="road"
        title={gettext("Roadmap")}
        sub={
          gettext(
            "bars by forecast date; red is each project's critical path, the chain that sets its last end; scroll to zoom"
          )
        }
        tip={
          gettext(
            "When each change is forecast to start and end, and which ones hold up the rest. The flow view shows how changes moved between statuses in the picked range."
          )
        }
      >
        <:extra>
          <div class="legend">
            <span><i class="done"></i>{gettext("done")}</span>
            <span><i class="running"></i>{gettext("in progress")}</span>
            <span><i class="eta"></i>{gettext("forecast")}</span>
            <span><i class="approved"></i>{gettext("approved")}</span>
            <span><i class="draft"></i>{gettext("draft")}</span>
          </div>
        </:extra>
        <p class="explain">
          {gettext(
            "Forecast: tokens left = estimate × the repo's measured actual/estimate − tokens spent, then days = tokens left ÷ pace (%{paces}). A change starts when the last change it depends on ends. The text after a bar reads tasks, then tokens spent of the projected total.",
            paces: @paces
          )}
        </p>
        <Chart.plot id="road" plot={@road} role="img" aria-label={gettext("roadmap of the changes")} />
      </Chart.panel>

      <div class="two">
        <Chart.panel
          id="estAct"
          title={gettext("Estimate against actual")}
          sub={
            gettext(
              "finished changes filled, running ones projected and hollow; lines at equal, +25% and −20%"
            )
          }
          tip={
            gettext(
              "Each dot compares what a change was estimated to cost with what it cost, or is projected to cost while it runs. Dots above the dashed +25% line ran over."
            )
          }
          chart="chart tall"
          plot={@est_act}
        />
        <div class="panel" id="specs">
          <div class="ph">
            <h2>{gettext("Specs")}</h2>
            <Parts.tip text={
              gettext(
                "How many requirements each capability has, and how many of their scenarios are linked to a test that protects them."
              )
            } />
            <span class="sub">
              {gettext("requirements per capability and the share whose scenarios link to a test")}
            </span>
          </div>
          <div class="tbl">
            <table class="t">
              <thead>
                <tr>
                  <th>{gettext("Capability")}</th>
                  <th>{gettext("Repo")}</th>
                  <th class="num">{gettext("Requirements")}</th>
                  <th class="num">{gettext("Scenarios")}</th>
                  <th>{gettext("Linked to a test")}</th>
                </tr>
              </thead>
              <tbody>
                <tr>
                  <td colspan="5" class="muted">
                    {gettext("Not collected yet: the projects do not report their specs.")}
                    <Parts.miss />
                  </td>
                </tr>
              </tbody>
            </table>
          </div>
        </div>
      </div>

      <div class="panel" id="changes">
        <div class="ph">
          <h2>{gettext("All changes")}</h2>
          <Parts.tip text={
            gettext(
              "Every change with its state, cost and forecast end. A change that waits names the unfinished change it waits on."
            )
          } />
          <span class="sub">
            {gettext(
              "by forecast end; actual/estimate for running changes compares tokens spent with the share of tasks done"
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
                <th class="num">{gettext("Est.")}</th>
                <th class="num">{gettext("Actual")}</th>
                <th class="num">{gettext("Act/Est")}</th>
                <th class="num">{gettext("Forecast end")}</th>
                <th>{gettext("Depends on")}</th>
                <th class="num">{gettext("Days")}</th>
              </tr>
            </thead>
            <tbody class="plist">
              <tr
                :for={row <- @shown}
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
                <td class="muted approved-by">{approver(row.approved_by)}</td>
                <td class="tasks">
                  <span class="prog"><i style={"width:#{share(row.ticked, row.total)}%"}></i></span><span class="muted">{row.ticked}/{row.total}</span>
                </td>
                <td class="num estimate">{k(row.estimate)}k</td>
                <td class="num spent">{if row.spent > 0, do: "#{k(row.spent)}k", else: "–"}</td>
                <td class={["num", ratio_class(row.actual_ratio)]}>{ratio(row.actual_ratio)}</td>
                <td class="num">
                  <span :if={Schedule.done?(row.status)} class="muted">{Format.day(row.end)}</span>
                  <span :if={not Schedule.done?(row.status)}>{Format.day(row.end)}</span>
                </td>
                <td class="muted">
                  {if row.depends_on == [], do: "–", else: Enum.join(row.depends_on, ", ")}
                </td>
                <td class="num">{Format.decimal(row.days, 1)}</td>
              </tr>
              <tr :if={@shown == []}>
                <td colspan="12" class="muted empty">{gettext("Nothing here")}</td>
              </tr>
            </tbody>
          </table>
        </div>
        <div class="pnav">
          <button type="button" phx-click="go" phx-value-page={@page - 1} disabled={@page <= 1}>
            {gettext("← Prev")}
          </button>
          <span>
            {gettext("%{page} / %{pages} · %{count} items", page: @page, pages: @pages, count: @total)}
          </span>
          <button type="button" phx-click="go" phx-value-page={@page + 1} disabled={@page >= @pages}>
            {gettext("Next →")}
          </button>
        </div>
      </div>
    </Layouts.app>
    """
  end
end
