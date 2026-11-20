defmodule LagrangeConsoleWeb.WaitingLive do
  @moduledoc """
  Waiting (`monitoring-console/FR-002`): the open asks, holds and items by
  who can answer them and how long they wait, their history, and the list
  oldest first, filtered by who and kind, in pages of 25.
  """
  use LagrangeConsoleWeb, :live_view

  alias LagrangeConsole.{Reads, Waits, Work}
  alias LagrangeConsoleWeb.{LivePage, Parts}

  @whos [{"all", "all"}, {"person", "person only"}, {"orchestrator", "orchestrator can"}]
  @history_days 14

  @impl Phoenix.LiveView
  def mount(_params, _session, socket),
    do: {:ok, LivePage.watch(socket, Waits.kinds())}

  @impl Phoenix.LiveView
  def handle_params(params, _uri, socket) do
    {:noreply,
     socket
     |> assign(
       who: pick(params["who"], Enum.map(@whos, &elem(&1, 0))),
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
    actor = socket.assigns.current_user
    now = DateTime.utc_now()
    scope = socket.assigns.project
    states = Reads.states(Waits.kinds() ++ Work.kinds() ++ ["openspec.change"], actor)
    waits = Waits.open(states, scope, now)

    {rows, pages} =
      waits
      |> Waits.filter(socket.assigns.who, socket.assigns.kind)
      |> Waits.page(socket.assigns.page)

    changes = Reads.changes(Waits.kinds(), DateTime.add(now, -@history_days * 86_400), actor)

    assign(socket,
      summary: Waits.summary(waits),
      rows: rows,
      pages: pages,
      page: min(socket.assigns.page, pages),
      history: Waits.history(changes, scope),
      projects: Work.projects(states, socket.assigns.seen),
      whos: @whos
    )
  end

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

  @impl Phoenix.LiveView
  def render(assigns) do
    ~H"""
    <Layouts.app page="Waiting" path="/waiting" project={@project} projects={@projects} waiting={@summary.open}>
      <div class="two">
        <div class="panel">
          <div class="ph"><h2>Who can answer, and how long it waits</h2></div>
          <div class="pb"><Parts.wait_summary summary={@summary} /></div>
        </div>
        <div class="panel" id="answered">
          <div class="ph"><h2>Time to answer, last {length(Enum.uniq_by(@history.answered, & &1.day))} days</h2><span class="sub">decided items, median and 90th percentile</span></div>
          <ul class="rows">
            <li :for={a <- @history.answered}>
              <span class="grow">{a.day} · {a.who}</span>
              <span class="num">p50 {Waits.age(a.p50)} · p90 {Waits.age(a.p90)}</span>
            </li>
          </ul>
          <p :if={@history.answered == []} class="muted">No item answered yet.</p>
        </div>
      </div>

      <div class="panel" id="opened">
        <div class="ph"><h2>Opened per day, by kind</h2></div>
        <ul class="rows">
          <li :for={o <- @history.opened}><span class="grow">{o.day} · {o.kind}</span><span class="num">{o.count}</span></li>
        </ul>
        <p :if={@history.opened == []} class="muted">Nothing opened in the last 14 days.</p>
      </div>

      <div class="panel" id="waits">
        <div class="filters">
          <label>Who</label>
          <span class="seg">
            <a :for={{who, name} <- @whos} href={href(assigns, %{"who" => who, "page" => 1})} aria-pressed={to_string(who == @who)}>{name}</a>
          </span>
          <label>Kind</label>
          <span class="seg">
            <a :for={kind <- ~w(all hold ask item)} href={href(assigns, %{"kind" => kind, "page" => 1})} aria-pressed={to_string(kind == @kind)}>{kind}</a>
          </span>
        </div>
        <table class="wl">
          <thead>
            <tr><th>Kind</th><th>Who</th><th>Repository</th><th>Change</th><th>Reason</th><th>Placed by</th><th>Age</th><th>Next</th></tr>
          </thead>
          <tbody>
            <tr :for={w <- @rows} data-wait={w.id} class={[w.overdue? && "overdue"]}>
              <td>{w.kind}</td>
              <td><span class={["who", if(w.who == "person", do: "person", else: "orch")]}>{if w.who == "person", do: "person only", else: "orchestrator can"}</span></td>
              <td>{w.repo}</td>
              <td>{w.change}</td>
              <td>{w.reason}</td>
              <td>{w.by}</td>
              <td class={["age", w.overdue? && "over"]}>{Waits.age(w.age)}<span :if={w.overdue?}> · overdue</span></td>
              <td><code>{w.command}</code></td>
            </tr>
          </tbody>
        </table>
        <p :if={@rows == []} class="muted">Nothing waits.</p>
        <nav :if={@pages > 1} class="pnav" aria-label="Pages">
          <a :for={n <- 1..@pages} href={href(assigns, %{"page" => n})} aria-current={if(n == @page, do: "page")}>{n}</a>
        </nav>
      </div>
    </Layouts.app>
    """
  end
end
