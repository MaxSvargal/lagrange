defmodule LagrangeConsoleWeb.WaitingLive do
  @moduledoc """
  Waiting (`monitoring-console/FR-002`): the open asks, holds and items by
  who can answer them and how long they wait, their history, and the list
  oldest first, filtered by who and kind, in pages of 25.
  """
  use LagrangeConsoleWeb, :live_view

  alias LagrangeConsole.{Projects, Reads, Waits, Work}
  alias LagrangeConsoleWeb.{Chart, LivePage, Parts}

  @whos ~w(all person orchestrator)
  @kinds ~w(hold ask item plan)
  @history_days 14
  @age_buckets [
    {"< 1 h", 0, 3600},
    {"1–6 h", 3600, 21_600},
    {"6–24 h", 21_600, 86_400},
    {"1–3 d", 86_400, 259_200},
    {"> 3 d", 259_200, nil}
  ]

  @impl Phoenix.LiveView
  def mount(_params, _session, socket),
    do: {:ok, LivePage.watch(socket, Waits.kinds())}

  @impl Phoenix.LiveView
  def handle_params(params, _uri, socket) do
    {:noreply,
     socket
     |> assign(
       who: if(params["who"] in @whos, do: params["who"], else: "all"),
       kind: params["kind"] || "all",
       page: page(params["page"])
     )
     |> load()}
  end

  @impl Phoenix.LiveView
  def handle_event("go", params, socket),
    do:
      {:noreply,
       push_patch(socket, to: href(socket.assigns, Map.take(params, ~w(who kind page))))}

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
    kind = if socket.assigns.kind in @kinds, do: socket.assigns.kind, else: "all"
    shown = Waits.filter(waits, socket.assigns.who, kind)

    {rows, pages} = Waits.page(shown, socket.assigns.page)
    changes = Reads.changes(Waits.kinds(), DateTime.add(now, -@history_days * 86_400))
    history = Waits.history(changes, scope)
    days = Enum.map((@history_days - 1)..0//-1, &Date.add(DateTime.to_date(now), -&1))
    cats = Enum.map(days, &Calendar.strftime(&1, "%d.%m"))

    assign(socket,
      summary: Waits.summary(waits),
      rows: rows,
      total: length(shown),
      pages: pages,
      page: min(socket.assigns.page, pages),
      kind: kind,
      kinds: ["all" | @kinds],
      answer: answer(history.answered, days, cats),
      age: age(waits),
      open: open(waits, changes, scope, days, cats, now),
      projects: Work.projects(states, socket.assigns.seen),
      whos: @whos
    )
  end

  defp answer(answered, days, cats) do
    at = fn who, key ->
      for day <- days do
        case Enum.find(answered, &(&1.day == Date.to_iso8601(day) and &1.who == who)) do
          nil -> nil
          a -> Float.round(max(Map.fetch!(a, key) / 3600, 0.1), 2)
        end
      end
    end

    %{
      kind: "lines",
      views: ["line", "bar"],
      cats: cats,
      series:
        if(answered == [],
          do: [],
          else: [
            %{name: gettext("person p50"), data: at.("person", :p50), color: "--crit"},
            %{
              name: gettext("person p90"),
              data: at.("person", :p90),
              color: "--crit",
              dash: true
            },
            %{name: gettext("orchestrator p50"), data: at.("orchestrator", :p50), color: "--c4"},
            %{
              name: gettext("orchestrator p90"),
              data: at.("orchestrator", :p90),
              color: "--c4",
              dash: true
            }
          ]
        ),
      axes: [%{name: gettext("hours"), log: true, min: 0.1, fmt: "h"}],
      marks: [%{y: 24, label: gettext("24 h")}]
    }
  end

  defp bucket("< 1 h"), do: gettext("< 1 h")
  defp bucket("1–6 h"), do: gettext("1–6 h")
  defp bucket("6–24 h"), do: gettext("6–24 h")
  defp bucket("1–3 d"), do: gettext("1–3 d")
  defp bucket("> 3 d"), do: gettext("> 3 d")

  defp age(waits) do
    counts = fn who ->
      for {_label, from, to} <- @age_buckets,
          do:
            Enum.count(waits, &(&1.who == who and &1.age >= from and (to == nil or &1.age < to)))
    end

    %{
      kind: "stacked",
      views: ["stacked bar", "100%"],
      cats: Enum.map(@age_buckets, &bucket(elem(&1, 0))),
      names: [gettext("person only"), gettext("orchestrator can")],
      matrix: [counts.("person"), counts.("orchestrator")],
      colors: ["--crit", "--c4"]
    }
  end

  defp open(waits, changes, scope, days, cats, now) do
    spans =
      Enum.map(waits, &{&1.kind, &1.since, nil}) ++
        for %{from: %{"status" => "open"} = from, to: %{"status" => "closed"}} = c <- changes,
            Projects.in?(scope, from["repo"]),
            since = parse(from["since"]),
            since != nil,
            do: {String.replace_prefix(c.subject_kind, "loop.", ""), since, c.changed_at}

    kinds = Enum.filter(@kinds, fn k -> Enum.any?(spans, &(elem(&1, 0) == k)) end)

    moments =
      Enum.map(days, fn day ->
        Enum.min([DateTime.new!(Date.add(day, 1), ~T[00:00:00]), now], DateTime)
      end)

    %{
      kind: "stacked",
      views: ["area", "stacked bar", "100%"],
      cats: cats,
      names: Enum.map(kinds, &Parts.item_kind/1),
      matrix:
        for k <- kinds do
          for at <- moments do
            Enum.count(spans, fn {kind, since, until} ->
              kind == k and not DateTime.after?(since, at) and
                (until == nil or DateTime.after?(until, at))
            end)
          end
        end
    }
  end

  defp parse(text) when is_binary(text) do
    case DateTime.from_iso8601(text) do
      {:ok, at, _} -> at
      _ -> nil
    end
  end

  defp parse(_text), do: nil

  defp page(nil), do: 1

  defp page(text) do
    case Integer.parse(to_string(text)) do
      {n, ""} when n > 0 -> n
      _ -> 1
    end
  end

  defp href(assigns, changes) do
    query =
      %{"who" => assigns.who, "kind" => assigns.kind, "page" => to_string(assigns.page)}
      |> Map.merge(changes)
      |> Enum.reject(fn {k, v} -> v == "all" or {k, v} == {"page", "1"} end)

    if query == [], do: "/waiting", else: "/waiting?" <> URI.encode_query(query)
  end

  defp who("all"), do: gettext("all")
  defp who("person"), do: gettext("person only")
  defp who(_orchestrator), do: gettext("orchestrator can")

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
      range={@range}
    >
      <div class="two">
        <div class="panel">
          <div class="ph">
            <h2>{gettext("Who can answer, and how long it waits")}</h2>
            <Parts.tip text={
              gettext(
                "Questions and pauses that stop work until someone answers. Some only a person can answer; the AI coordinator can settle the rest. The longer an item waits, the longer the work behind it stands still."
              )
            } />
            <span class="sub">{gettext("each dot is one open item")}</span>
          </div>
          <div class="pb"><Parts.wait_summary summary={@summary} /></div>
        </div>
        <div style="display:grid;gap:16px">
          <Chart.panel
            id="wAnswer"
            title={gettext("Time to answer, last 14 days")}
            sub={gettext("decided items, p50 solid, p90 dashed")}
            tip={
              gettext(
                "How long decided items waited before someone answered, per day: p50 is the typical wait, p90 the slow tail. Above the 24 h line work stood still for a day."
              )
            }
            plot={@answer}
          />
          <Chart.panel
            id="wAge"
            title={gettext("Age now, by who can answer")}
            tip={
              gettext(
                "How long the open items have waited so far, split by who can answer them: only a person, or the AI coordinator too."
              )
            }
            plot={@age}
          />
        </div>
      </div>

      <Chart.panel
        id="wTime"
        title={gettext("Open over time, by kind")}
        tip={
          gettext(
            "How many items were open at the end of each day of the last 14 days, by kind. A growing band means answers fall behind."
          )
        }
        plot={@open}
      />

      <div class="panel" id="waits">
        <div class="filters">
          <label>{gettext("Who")}</label>
          <span class="seg">
            <button
              :for={w <- @whos}
              type="button"
              phx-click="go"
              phx-value-who={w}
              phx-value-page="1"
              aria-pressed={to_string(w == @who)}
            >{who(w)}</button>
          </span>
          <label>{gettext("Kind")}</label>
          <span class="seg">
            <button
              :for={k <- @kinds}
              type="button"
              phx-click="go"
              phx-value-kind={k}
              phx-value-page="1"
              aria-pressed={to_string(k == @kind)}
            >{Parts.item_kind(k)}</button>
          </span>
        </div>
        <ul class="wl plist">
          <li :for={w <- @rows} data-wait={w.id} class={[w.overdue? && "overdue"]}>
            <span class={["sev", w.overdue? && "over"]}></span>
            <div>
              <div class="t">
                {Parts.item_kind(w.item_kind || w.kind)}: {w.change || w.id}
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
          <li :if={@rows == []} class="muted" style="padding:12px">{gettext("Nothing here")}</li>
        </ul>
        <div class="pnav">
          <button
            type="button"
            phx-click="go"
            phx-value-page={@page - 1}
            disabled={@page <= 1}
          >{gettext("← Prev")}</button>
          <span>
            {gettext("%{page} / %{pages} · %{count} items", page: @page, pages: @pages, count: @total)}
          </span>
          <button
            type="button"
            phx-click="go"
            phx-value-page={@page + 1}
            disabled={@page >= @pages}
          >{gettext("Next →")}</button>
        </div>
      </div>
    </Layouts.app>
    """
  end
end
