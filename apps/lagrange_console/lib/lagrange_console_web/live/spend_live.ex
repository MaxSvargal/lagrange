defmodule LagrangeConsoleWeb.SpendLive do
  @moduledoc """
  Spend (`monitoring-console/FR-005`): dollars of the last week, each
  account's use of its limit, shared by all projects, spend by actor and by
  account per day, and dollars and agent hours per archived change.
  """
  use LagrangeConsoleWeb, :live_view

  alias LagrangeConsole.{Reads, Spend, Work}
  alias LagrangeConsoleWeb.{Chart, LivePage, Parts, Plots}

  @archive_days 90
  @days 14
  @week 7 * 86_400

  @impl Phoenix.LiveView
  def mount(_params, _session, socket),
    do: {:ok, socket |> LivePage.watch(["account.limit"]) |> load()}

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
    states = Reads.states(["account.limit", "openspec.change" | Work.kinds()])
    changes = for %{subject_kind: "openspec.change"} = s <- states, do: s
    turns = Reads.events(["loop_turn"], @archive_days * 86_400, scope)
    names = Map.new(Reads.sources(), &{&1.id, &1.name})
    week = Enum.filter(turns, &(DateTime.diff(now, &1.at) <= @week))
    per_change = Spend.per_change(changes, turns)

    assign(socket,
      week: Spend.totals(week),
      limits: Spend.limits(states),
      per_change: per_change,
      plots: %{
        limits: limits_plot(Spend.limits(states)),
        actors: actors_plot(week, names),
        accounts: accounts_plot(turns, Date.utc_today()),
        changes: changes_plot(per_change)
      },
      projects: Work.projects(states, socket.assigns.seen)
    )
  end

  defp limits_plot(limits),
    do: %{
      kind: "limits",
      views: ["bullet", "gauge"],
      names: Enum.map(limits, & &1.account),
      vals: Enum.map(limits, &round(&1.used * 100))
    }

  defp actors_plot(turns, names) do
    shares =
      turns
      |> Enum.group_by(&actor(&1, names))
      |> Enum.map(fn {label, list} -> {label, list |> Enum.map(&usd/1) |> Enum.sum()} end)
      |> Enum.filter(fn {_label, usd} -> usd > 0 end)
      |> Enum.sort_by(&elem(&1, 1), :desc)

    %{
      kind: "share",
      views: ["bar", "ring", "treemap"],
      fmt: "usd",
      names: Enum.map(shares, &elem(&1, 0)),
      vals: Enum.map(shares, &Float.round(elem(&1, 1) * 1.0, 2))
    }
  end

  defp actor(turn, names) do
    machine = names[turn.source_id] || "?"

    if turn.lane,
      do: Plots.actor_label(machine, {:orchestrator, nil}),
      else: Plots.actor_label(machine, {:loop, turn.repo})
  end

  defp accounts_plot(turns, today) do
    days = for i <- (@days - 1)..0//-1, do: Date.add(today, -i)
    cells = Enum.group_by(turns, &{&1.account || "unknown", DateTime.to_date(&1.at)}, &usd/1)
    accounts = cells |> Map.keys() |> Enum.map(&elem(&1, 0)) |> Enum.uniq() |> Enum.sort()

    %{
      kind: "stacked",
      views: ["area", "stacked bar", "100%"],
      fmt: "usd",
      cats: Enum.map(days, &Format.date/1),
      names: accounts,
      matrix:
        for a <- accounts do
          for d <- days, do: Float.round(Enum.sum(Map.get(cells, {a, d}, [0])) * 1.0, 2)
        end
    }
  end

  defp changes_plot(per_change),
    do: %{
      kind: "xy",
      views: ["bar", "scatter"],
      x: %{name: "$"},
      y: %{name: gettext("agent hours")},
      points:
        for c <- per_change do
          %{
            x: Float.round(c.usd * 1.0, 2),
            y: Float.round(c.hours * 1.0, 1),
            name: c.change,
            tip:
              gettext("%{usd} · %{hours} agent hours",
                usd: Format.usd(c.usd),
                hours: Format.decimal(c.hours, 1)
              )
          }
        end,
      bar: %{
        names: Enum.map(per_change, & &1.change),
        vals: Enum.map(per_change, &Float.round(&1.usd * 1.0, 2)),
        fmt: "usd"
      }
    }

  defp usd(%{data: data}) when is_number(:erlang.map_get("usd", data)), do: data["usd"]
  defp usd(_turn), do: 0

  defp per_change_usd([]), do: 0
  defp per_change_usd(list), do: Enum.sum(Enum.map(list, & &1.usd)) / length(list)

  @impl Phoenix.LiveView
  def render(assigns) do
    ~H"""
    <Layouts.app
      locale={@locale}
      address={@locale_address}
      page="Spend"
      path="/spend"
      project={@project}
      projects={@projects}
      range={@range}
    >
      <div class="kpis">
        <div class="kpi" id="kpi-week">
          <div class="l">
            {gettext("Spend, week")}<Parts.tip text={
              gettext(
                "What the AI assistants cost: the volume of their work and its price per subscription, per improvement and per day."
              )
            } />
          </div>
          <div class="v">{Format.usd(@week.usd)}</div>
          <div class="s">
            {if @project,
              do: gettext("%{project}'s share of the shared seats", project: @project),
              else: gettext("all accounts")}
          </div>
        </div>
        <div class={["kpi", Enum.any?(@limits, & &1.near?) && "crit"]} id="kpi-fullest">
          <div class="l">
            {gettext("Fullest account")}<Parts.tip text={
              gettext(
                "The subscription closest to its limit; at 100% its work stops until the limit resets."
              )
            } />
          </div>
          <%= case @limits do %>
            <% [top | _] -> %>
              <div class="v" data-fullest={top.account}>{Format.percent(top.used)}</div>
              <div class="s">
                {gettext("%{account} · %{window} limit, shared by all projects",
                  account: top.account,
                  window: top.window || gettext("weekly")
                )}
              </div>
            <% [] -> %>
              <div class="v"><Parts.miss /></div>
              <div class="s">{gettext("no account reports its limit yet")}</div>
          <% end %>
        </div>
        <div class="kpi" id="kpi-per-change">
          <div class="l">
            {gettext("Per finished change")}<Parts.tip text={
              gettext("The average cost of an archived change: the list price of its tokens.")
            } />
          </div>
          <div class="v">{Format.usd(per_change_usd(@per_change))}</div>
          <div class="s">
            {ngettext(
              "%{count} change, list price of their tokens",
              "%{count} changes, list price of their tokens",
              length(@per_change)
            )}
          </div>
        </div>
      </div>

      <div class="two">
        <Chart.panel
          id="limits"
          title={gettext("Weekly limit per account")}
          sub={gettext("seats are shared, so this does not follow the project switch")}
          tip={
            gettext(
              "How much of each subscription's limit is used. When a subscription runs out, its work stops until the limit resets."
            )
          }
          plot={@plots.limits}
        />
        <Chart.panel
          id="spendActor"
          title={gettext("Spend by actor")}
          tip={gettext("What each loop and orchestrator spent in the last 7 days.")}
          plot={@plots.actors}
        />
        <Chart.panel
          id="spendAcc"
          title={gettext("Spend by account")}
          tip={gettext("What each subscription spent per day over the last 14 days.")}
          plot={@plots.accounts}
        />
        <Chart.panel
          id="perChange"
          title={gettext("Cost per finished change")}
          tip={gettext("Dollars and agent hours of each archived change, from its turns.")}
          plot={@plots.changes}
        />
      </div>
    </Layouts.app>
    """
  end
end
