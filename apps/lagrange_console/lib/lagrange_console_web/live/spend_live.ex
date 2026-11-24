defmodule LagrangeConsoleWeb.SpendLive do
  @moduledoc """
  Spend (`monitoring-console/FR-005`): tokens and dollars per account,
  change and day in the chosen range, each account's use of its limit,
  shared by all projects, and dollars and hours per archived change.
  """
  use LagrangeConsoleWeb, :live_view

  alias LagrangeConsole.{Figures, Reads, Spend, Work}
  alias LagrangeConsoleWeb.{LivePage, Parts}

  @archive_days 90

  @impl Phoenix.LiveView
  def mount(_params, _session, socket), do: {:ok, LivePage.watch(socket, ["account.limit"])}

  @impl Phoenix.LiveView
  def handle_params(params, _uri, socket),
    do: {:noreply, socket |> assign(:range, LivePage.range(params, "7d")) |> load()}

  @impl Phoenix.LiveView
  def handle_info(message, socket) do
    case LivePage.message(message, socket) do
      {:reload, socket} -> {:noreply, load(socket)}
      {:wait, socket} -> {:noreply, socket}
    end
  end

  defp load(socket) do
    scope = socket.assigns.project
    {_name, seconds} = socket.assigns.range
    states = Reads.states(["account.limit", "openspec.change" | Work.kinds()])
    changes = for %{subject_kind: "openspec.change"} = s <- states, do: s
    turns = Reads.events(["loop_turn"], max(seconds, @archive_days * 86_400), scope)
    from = DateTime.add(DateTime.utc_now(), -seconds)
    in_range = Enum.filter(turns, &(DateTime.compare(&1.at, from) != :lt))

    assign(socket,
      totals: Spend.totals(in_range),
      limits: Spend.limits(states),
      per_change: Spend.per_change(changes, turns),
      projects: Work.projects(states, socket.assigns.seen)
    )
  end

  defp usd(n), do: "$#{:erlang.float_to_binary(n / 1, decimals: 2)}"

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
    >
      <div class="filters">
        <label>{gettext("Range")}</label>
        <Parts.ranges path="/spend" range={elem(@range, 0)} ranges={LivePage.ranges()} />
      </div>
      <div class="kpis">
        <div class="kpi">
          <div class="l">{gettext("Spend")}</div><div class="v">{usd(@totals.usd)}</div><div class="s">
            {ngettext("%{amount} token", "%{amount} tokens", round(@totals.tokens),
              amount: Parts.tokens(@totals.tokens)
            )}
          </div>
        </div>
        <div class={["kpi", Enum.any?(@limits, & &1.near?) && "crit"]}>
          <div class="l">{gettext("Fullest account")}</div>
          <%= case @limits do %>
            <% [top | _] -> %>
              <div class="v">{Figures.percent(top.used)}</div><div class="s">{top.account}</div>
            <% [] -> %>
              <div class="v"><Parts.miss /></div>
          <% end %>
        </div>
      </div>

      <div class="two">
        <div class="panel" id="limits">
          <div class="ph">
            <h2>{gettext("Use of each account's limit")}</h2><span class="sub">{gettext(
              "shared by all projects"
            )}</span>
          </div>
          <ul class="rows">
            <li :for={l <- @limits} data-account={l.account} class={[l.near? && "near"]}>
              <span class="grow">{l.account} · {l.window || gettext("limit")}</span>
              <span class="prog"><i style={"width:#{min(round(l.used * 100), 100)}%"}></i></span>
              <span class="num used">{Figures.percent(l.used)}</span>
              <span :if={l.near?} class="mark stale">{gettext("near its limit")}</span>
            </li>
          </ul>
          <p :if={@limits == []} class="muted">
            <Parts.miss /> {gettext("no account reports its limit")}
          </p>
        </div>
        <div class="panel" id="accounts">
          <div class="ph">
            <h2>{gettext("Per account")}</h2>
          </div>
          <ul class="rows">
            <li :for={a <- @totals.accounts} data-spend-account={a.key}>
              <span class="grow">{a.key}</span><span class="num">{Parts.tokens(a.tokens)} · {usd(
                a.usd
              )}</span>
            </li>
          </ul>
          <p :if={@totals.accounts == []} class="muted">{gettext("No turn in this range.")}</p>
        </div>
        <div class="panel" id="per-change">
          <div class="ph">
            <h2>{gettext("Per change")}</h2>
          </div>
          <ul class="rows">
            <li :for={c <- @totals.changes} data-spend-change={c.key}>
              <span class="grow"><code>{c.key}</code></span><span class="num">{Parts.tokens(c.tokens)} · {usd(
                c.usd
              )}</span>
            </li>
          </ul>
        </div>
        <div class="panel" id="per-day">
          <div class="ph">
            <h2>{gettext("Per day")}</h2>
          </div>
          <ul class="rows">
            <li :for={d <- @totals.days} data-day={d.key}>
              <span class="grow">{d.key}</span><span class="num">{Parts.tokens(d.tokens)} · {usd(
                d.usd
              )}</span>
            </li>
          </ul>
        </div>
      </div>

      <div class="panel" id="archived">
        <div class="ph">
          <h2>{gettext("Cost per archived change")}</h2><span class="sub">{gettext(
            "dollars and agent hours of its turns"
          )}</span>
        </div>
        <ul class="rows">
          <li :for={c <- @per_change} data-archived={c.change}>
            <span class="grow"><code>{c.change}</code> · {c.repo}</span><span class="num">{usd(c.usd)} · {Float.round(
              c.hours / 1,
              1
            )} h</span>
          </li>
        </ul>
        <p :if={@per_change == []} class="muted">{gettext("No archived change with turns kept.")}</p>
      </div>
    </Layouts.app>
    """
  end
end
