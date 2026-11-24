defmodule LagrangeConsoleWeb.SpendLive do
  @moduledoc """
  Spend (`monitoring-console/FR-005`): tokens and dollars per account,
  change and day in the chosen range, each account's use of its limit,
  shared by all projects, and dollars and hours per archived change.
  """
  use LagrangeConsoleWeb, :live_view

  alias LagrangeConsole.{Reads, Spend, Work}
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
      <:lead>
        {gettext(
          "What the AI assistants cost: the volume of their work and its price per subscription, per improvement and per day, and how close each subscription is to its limit. When a subscription runs out, its work stops until the limit resets."
        )}
      </:lead>
      <div class="filters">
        <label>{gettext("Range")}</label>
        <Parts.ranges path="/spend" range={elem(@range, 0)} ranges={LivePage.ranges()} />
      </div>
      <div class="kpis">
        <div class="kpi">
          <div class="l">{gettext("Spend")}</div>
          <p class="hint">{gettext("What the AI assistants' work cost in this period.")}</p><div class="v">
            {Format.usd(@totals.usd)}
          </div><div class="s">
            {ngettext("%{amount} token", "%{amount} tokens", round(@totals.tokens),
              amount: Format.tokens(@totals.tokens)
            )}
          </div>
        </div>
        <div class={["kpi", Enum.any?(@limits, & &1.near?) && "crit"]}>
          <div class="l">{gettext("Fullest account")}</div>
          <p class="hint">
            {gettext(
              "The subscription closest to its limit; at 100 % its work stops until the limit resets."
            )}
          </p>
          <%= case @limits do %>
            <% [top | _] -> %>
              <div class="v">{Format.percent(top.used)}</div><div class="s">{top.account}</div>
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
              <span class="num used">{Format.percent(l.used)}</span>
              <span :if={l.near?} class="mark stale">{gettext("near its limit")}</span>
            </li>
          </ul>
          <p :if={@limits == []} class="muted">
            {gettext("No subscription reports its limit yet, so how much is left is unknown.")}
          </p>
        </div>
        <div class="panel" id="accounts">
          <div class="ph">
            <h2>{gettext("Per account")}</h2>
          </div>
          <ul class="rows">
            <li :for={a <- @totals.accounts} data-spend-account={a.key}>
              <span class="grow">{a.key}</span><span class="num">{Format.tokens(a.tokens)} · {Format.usd(
                a.usd
              )}</span>
            </li>
          </ul>
          <p :if={@totals.accounts == []} class="muted">
            {gettext("The AI assistants did no work in this period, so there is nothing to pay for.")}
          </p>
        </div>
        <div class="panel" id="per-change">
          <div class="ph">
            <h2>{gettext("Per change")}</h2>
          </div>
          <ul class="rows">
            <li :for={c <- @totals.changes} data-spend-change={c.key}>
              <span class="grow"><code>{c.key}</code></span><span class="num">{Format.tokens(c.tokens)} · {Format.usd(
                c.usd
              )}</span>
            </li>
          </ul>
          <p :if={@totals.changes == []} class="muted">
            {gettext("The AI assistants did no work in this period, so there is nothing to pay for.")}
          </p>
        </div>
        <div class="panel" id="per-day">
          <div class="ph">
            <h2>{gettext("Per day")}</h2>
          </div>
          <ul class="rows">
            <li :for={d <- @totals.days} data-day={d.key}>
              <span class="grow">{d.key}</span><span class="num">{Format.tokens(d.tokens)} · {Format.usd(
                d.usd
              )}</span>
            </li>
          </ul>
          <p :if={@totals.days == []} class="muted">
            {gettext("The AI assistants did no work in this period, so there is nothing to pay for.")}
          </p>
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
            <span class="grow"><code>{c.change}</code> · {c.repo}</span><span class="num">{Format.usd(
              c.usd
            )} · {Format.hours(c.hours)}</span>
          </li>
        </ul>
        <p :if={@per_change == []} class="muted">
          {gettext("No finished improvement has its cost recorded yet.")}
        </p>
      </div>
    </Layouts.app>
    """
  end
end
