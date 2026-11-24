defmodule LagrangeConsoleWeb.WaitingLive do
  @moduledoc """
  Waiting (`monitoring-console/FR-002`): the open asks, holds and items by
  who can answer them and how long they wait, their history, and the list
  oldest first, filtered by who and kind, in pages of 25.
  """
  use LagrangeConsoleWeb, :live_view

  alias LagrangeConsole.{Reads, Waits, Work}
  alias LagrangeConsoleWeb.{LivePage, Parts}

  @whos ~w(all person orchestrator)
  @history_days 14
  @age_buckets [
    {:under_hour, 0, 3600},
    {:hours, 3600, 21_600},
    {:day, 21_600, 86_400},
    {:days, 86_400, 259_200},
    {:over_days, 259_200, nil}
  ]

  @impl Phoenix.LiveView
  def mount(_params, _session, socket),
    do: {:ok, LivePage.watch(socket, Waits.kinds())}

  @impl Phoenix.LiveView
  def handle_params(params, _uri, socket) do
    {:noreply,
     socket
     |> assign(
       who: pick(params["who"], @whos),
       kind: pick(params["kind"], ~w(all hold ask item)),
       page: page(params["page"])
     )
     |> load()}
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
    states = Reads.states(Waits.kinds() ++ Work.kinds() ++ ["openspec.change"])
    waits = Waits.open(states, scope, now)

    {rows, pages} =
      waits
      |> Waits.filter(socket.assigns.who, socket.assigns.kind)
      |> Waits.page(socket.assigns.page)

    changes = Reads.changes(Waits.kinds(), DateTime.add(now, -@history_days * 86_400))
    history = Waits.history(changes, scope)
    ages = ages(waits)
    opened = days(history.opened)

    assign(socket,
      summary: Waits.summary(waits),
      rows: rows,
      pages: pages,
      page: min(socket.assigns.page, pages),
      history: history,
      ages: ages,
      age_max: ages |> Enum.map(&(&1.person + &1.orchestrator)) |> Enum.max(),
      opened: opened,
      opened_max: opened |> Enum.map(& &1.total) |> Enum.max(fn -> 0 end),
      days: @history_days,
      ticks: Parts.wait_ticks(),
      projects: Work.projects(states, socket.assigns.seen),
      whos: @whos
    )
  end

  defp ages(waits) do
    for {label, from, to} <- @age_buckets do
      in_bucket = Enum.filter(waits, &(&1.age >= from and (to == nil or &1.age < to)))
      n = &Enum.count(in_bucket, fn w -> w.who == &1 end)
      %{label: label, person: n.("person"), orchestrator: n.("orchestrator")}
    end
  end

  defp days(opened) do
    opened
    |> Enum.group_by(& &1.day, &{&1.kind, &1.count})
    |> Enum.sort()
    |> Enum.map(fn {day, kinds} ->
      %{day: day, kinds: kinds, total: kinds |> Enum.map(&elem(&1, 1)) |> Enum.sum()}
    end)
  end

  defp pct(_n, 0), do: 0
  defp pct(n, total), do: Float.round(n * 100 / total, 2)

  defp pick(value, allowed), do: if(value in allowed, do: value, else: "all")

  defp page(nil), do: 1

  defp page(text) do
    case Integer.parse(text) do
      {n, ""} when n > 0 -> n
      _ -> 1
    end
  end

  defp href(assigns, changes) do
    query =
      %{"who" => assigns.who, "kind" => assigns.kind, "page" => assigns.page}
      |> Map.merge(changes)
      |> Enum.reject(fn {k, v} -> v == "all" or {k, v} == {"page", 1} end)

    if query == [], do: "/waiting", else: "/waiting?" <> URI.encode_query(query)
  end

  defp who("all"), do: gettext("all")
  defp who("person"), do: gettext("person only")
  defp who(_orchestrator), do: gettext("orchestrator can")

  defp age_label(:under_hour), do: gettext("under 1 h")
  defp age_label(:hours), do: gettext("1 to 6 h")
  defp age_label(:day), do: gettext("6 to 24 h")
  defp age_label(:days), do: gettext("1 to 3 d")
  defp age_label(:over_days), do: gettext("over 3 d")

  @impl Phoenix.LiveView
  def render(assigns) do
    ~H"""
    <Layouts.app
      locale={@locale}
      address={@locale_address}
      page="Waiting"
      path="/waiting"
      project={@project}
      projects={@projects}
      waiting={@summary.open}
    >
      <:lead>
        {gettext(
          "Questions and pauses that stop work until someone answers. Some only a person can answer; the AI coordinator can settle the rest. The longer an item waits, the longer the work behind it stands still."
        )}
      </:lead>
      <div class="two">
        <div class="panel">
          <div class="ph">
            <h2>{gettext("Who can answer, and how long it waits")}</h2><span class="sub">{gettext(
              "each dot is one open item"
            )}</span>
          </div>
          <div class="pb"><Parts.wait_summary summary={@summary} /></div>
        </div>
        <div style="display:grid;gap:16px">
          <div class="panel" id="answered">
            <div class="ph">
              <h2>
                {ngettext(
                  "Time to answer, last %{count} day",
                  "Time to answer, last %{count} days",
                  @days
                )}
              </h2><span class="sub">{gettext("decided items, p50 solid, p90 faded")}</span>
            </div>
            <div class="pb">
              <div :if={@history.answered != []} class="wk">
                <span class="hd">{gettext("Day")}</span>
                <span class="hd num">{gettext("who")}</span>
                <div class="sticks">
                  <span :for={{seconds, label} <- @ticks} style={"left:#{Parts.age_at(seconds)}%"}>{Parts.tick(
                    label
                  )}</span>
                </div>
                <span class="hd num">{gettext("p50")}</span>
                <span class="hd num">{gettext("p90")}</span>
                <%= for a <- @history.answered do %>
                  <span>{String.slice(a.day, 5, 5)}</span>
                  <span class="num"><span class={[
                    "who",
                    if(a.who == "person", do: "person", else: "orch")
                  ]}>{Parts.who_mark(a.who)}</span></span>
                  <div class={["strip", if(a.who == "person", do: "p", else: "o")]}>
                    <b style={"left:#{Parts.age_at(a.p50)}%"}></b>
                    <b class="p90" style={"left:#{Parts.age_at(a.p90)}%"}></b>
                  </div>
                  <span class="num">{Format.duration(a.p50)}</span>
                  <span class="num">{Format.duration(a.p90)}</span>
                <% end %>
              </div>
              <p :if={@history.answered == []} class="muted">
                {gettext(
                  "No question has been answered in this period yet, so there is no answer time to show."
                )}
              </p>
            </div>
          </div>
          <div class="panel" id="ages">
            <div class="ph">
              <h2>{gettext("Age now, by who can answer")}</h2>
            </div>
            <div class="pb">
              <div class="agebars">
                <%= for b <- @ages do %>
                  <span>{age_label(b.label)}</span>
                  <div class="split">
                    <i class="who-p" style={"width:#{pct(b.person, @age_max)}%"}></i>
                    <i class="who-o" style={"width:#{pct(b.orchestrator, @age_max)}%"}></i>
                  </div>
                  <span class="num">{b.person + b.orchestrator}</span>
                <% end %>
              </div>
              <div class="legend" style="margin-top:8px">
                <span><i class="who-p"></i>{who("person")}</span><span><i class="who-o"></i>{who(
                  "orchestrator"
                )}</span>
              </div>
            </div>
          </div>
        </div>
      </div>

      <div class="panel" id="opened">
        <div class="ph">
          <h2>{gettext("Opened per day, by kind")}</h2>
          <span class="sub">{ngettext("last %{count} day", "last %{count} days", @days)}</span>
          <div class="spacer"></div>
          <div class="legend">
            <span :for={k <- ~w(hold ask item)}><i class={"wk-#{k}"}></i>{Parts.item_kind(k)}</span>
          </div>
        </div>
        <div class="pb">
          <div :if={@opened != []} class="dcols">
            <div
              :for={d <- @opened}
              class="dcol"
              title={gettext("%{day}: %{count} opened", day: d.day, count: d.total)}
            >
              <div class="dbar">
                <i
                  :for={{kind, n} <- d.kinds}
                  class={"wk-#{kind}"}
                  style={"height:#{pct(n, @opened_max)}%"}
                ></i>
              </div>
              <span>{String.slice(d.day, 5, 5)}</span>
            </div>
          </div>
          <p :if={@opened == []} class="muted">
            {ngettext(
              "Nothing new was opened in the last %{count} day. That is good: work went on without stops.",
              "Nothing new was opened in the last %{count} days. That is good: work went on without stops.",
              @days
            )}
          </p>
        </div>
      </div>

      <div class="panel" id="waits">
        <div class="filters">
          <label>{gettext("Who")}</label>
          <span class="seg">
            <a
              :for={who <- @whos}
              href={href(assigns, %{"who" => who, "page" => 1})}
              aria-pressed={to_string(who == @who)}
            >{who(who)}</a>
          </span>
          <label>{gettext("Kind")}</label>
          <span class="seg">
            <a
              :for={kind <- ~w(all hold ask item)}
              href={href(assigns, %{"kind" => kind, "page" => 1})}
              aria-pressed={to_string(kind == @kind)}
            >{Parts.item_kind(kind)}</a>
          </span>
        </div>
        <ul class="wl plist">
          <li :for={w <- @rows} data-wait={w.id} class={[w.overdue? && "overdue"]}>
            <span class={["sev", w.overdue? && "over"]}></span>
            <div>
              <div class="t">
                {Parts.item_kind(w.kind)}: {w.change || w.id}
                <span class={["who", if(w.who == "person", do: "person", else: "orch")]}>{who(w.who)}</span>
                <span :if={w.repo} class="tag">{w.repo}</span>
              </div>
              <div class="m">{Enum.join(Enum.reject([w.by, w.reason], &is_nil/1), " · ")}</div>
              <div class="m">{gettext("next:")} <code>{w.command}</code></div>
            </div>
            <div class={["age", w.overdue? && "over"]}>
              {Format.duration(w.age)}
              <%= if w.overdue? do %>
                <br />{gettext("overdue")}
              <% end %>
            </div>
          </li>
        </ul>
        <p :if={@rows == []} class="muted" style="padding:9px 14px">
          {gettext("Nothing is waiting for an answer. That is good: no work is held up.")}
        </p>
        <nav :if={@pages > 1} class="pnav" aria-label={gettext("Pages")}>
          <a
            :for={n <- 1..@pages}
            href={href(assigns, %{"page" => n})}
            aria-current={if(n == @page, do: "page")}
          >{n}</a>
        </nav>
      </div>
    </Layouts.app>
    """
  end
end
