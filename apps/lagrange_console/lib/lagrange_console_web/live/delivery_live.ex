defmodule LagrangeConsoleWeb.DeliveryLive do
  @moduledoc """
  Delivery (`monitoring-console/FR-011`): how work flows from approval to
  main over the last 14 days, from `LagrangeConsole.Delivery`, the pace
  figures over the last 7; a figure the events do not hold reads `†`. The
  figures are read on the connected mount only.
  """
  use LagrangeConsoleWeb, :live_view

  alias LagrangeConsole.{Delivery, Reads, Work}
  alias LagrangeConsoleWeb.{Chart, LivePage, Parts}

  @days 14
  @week 7 * 86_400
  @colors %{
    "defect" => "--crit",
    "flaky" => "--c4",
    "overload" => "--warn",
    "environment" => "--c5",
    "drift" => "--c3",
    "lost" => "--faint"
  }

  @impl Phoenix.LiveView
  def mount(_params, _session, socket), do: {:ok, socket |> LivePage.watch([]) |> load()}

  @impl Phoenix.LiveView
  def handle_info(message, socket) do
    case LivePage.message(message, socket) do
      {:reload, socket} -> {:noreply, load(socket)}
      {:wait, socket} -> {:noreply, socket}
    end
  end

  defp load(socket) do
    projects =
      Work.projects(
        Reads.states(Work.kinds() ++ ["openspec.change"]),
        socket.assigns.seen
      )

    socket |> assign(:projects, projects) |> figures(connected?(socket))
  end

  defp figures(socket, false), do: assign(socket, :delivery, nil)

  defp figures(socket, true) do
    now = DateTime.utc_now()
    from = DateTime.new!(Date.add(DateTime.to_date(now), 1 - @days), ~T[00:00:00])
    seconds = DateTime.diff(now, from) + 1
    events = Reads.events(Delivery.kinds(), seconds, socket.assigns.project, steps: :per_run)
    delivery = Delivery.build(events, {from, now})
    week = Delivery.build(events, {DateTime.add(now, -@week), now})
    flow = flow(events, delivery.days, now)

    changes =
      if is_list(delivery.changes),
        do: Enum.sort_by(delivery.changes, &(-(&1.lead_min || 0))),
        else: []

    assign(socket,
      delivery: delivery,
      week: week,
      changes: changes,
      repos: for(%{change: c, repo: r} <- events, is_binary(c), into: %{}, do: {c, r}),
      plots: %{
        flow: flow_plot(delivery.days, flow),
        reds: reds_plot(delivery.days),
        tokens: tokens_plot(delivery.days),
        returns: returns_plot(changes),
        ask: ask_plot(),
        spec: spec_plot(),
        lane: lane_plot(delivery.days)
      }
    )
  end

  defp flow(events, days, now) do
    days
    |> Task.async_stream(
      fn %{day: day} ->
        start = DateTime.new!(day, ~T[00:00:00])
        stop = Enum.min([DateTime.add(start, 86_400), now], DateTime)
        d = Delivery.build(events, {start, stop})
        landed = if is_number(d.per_day), do: round(d.per_day), else: 0
        {landed, d.lead}
      end,
      timeout: :infinity
    )
    |> Enum.map(fn {:ok, day} -> day end)
  end

  defp days_of(minutes), do: Float.round(minutes / 1440, 2)

  defp lead(minutes), do: gettext("%{amount} d", amount: Format.decimal(minutes / 1440, 1))

  defp cats(days), do: Enum.map(days, &Format.date(&1.day))

  defp flow_plot(days, flow),
    do: %{
      kind: "lines",
      views: ["bars + lines", "lines"],
      cats: cats(days),
      axes: [%{name: gettext("tasks landed"), integer: true}, %{name: gettext("lead time, days")}],
      series: [
        %{
          name: gettext("tasks landed"),
          bar: true,
          color: "--c2",
          data: Enum.map(flow, &elem(&1, 0))
        },
        %{name: gettext("lead time p50"), axis: 1, color: "--c1", data: quantiles(flow, :p50)},
        %{
          name: gettext("lead time p90"),
          axis: 1,
          color: "--c1",
          dash: true,
          data: quantiles(flow, :p90)
        }
      ]
    }

  defp quantiles(flow, key) do
    for {_landed, lead} <- flow, do: if(is_map(lead), do: days_of(lead[key]))
  end

  defp reds_plot(days),
    do: %{
      kind: "stacked",
      views: ["stacked bar", "100%", "area"],
      cats: cats(days),
      names: Enum.map(Delivery.causes(), &cause/1),
      colors: Enum.map(Delivery.causes(), &@colors[&1]),
      matrix:
        for c <- Delivery.causes() do
          for d <- days, do: Map.get(d.reds.causes, c, 0)
        end
    }

  defp cause("defect"), do: gettext("real defect")
  defp cause("flaky"), do: gettext("flaky, passed on rerun")
  defp cause("overload"), do: gettext("overload")
  defp cause("environment"), do: gettext("environment")
  defp cause("drift"), do: gettext("external drift")
  defp cause("lost"), do: gettext("lost run")

  defp tokens_plot(days) do
    models = days |> Enum.flat_map(&Map.keys(&1.models)) |> Enum.uniq() |> Enum.sort()

    %{
      kind: "stacked",
      views: ["stacked bar", "100%"],
      fmt: "k",
      cats: cats(days),
      names: models,
      matrix:
        for m <- models do
          for d <- days do
            case d.models[m] do
              %{per_task: n} when is_number(n) -> Float.round(n / 1000, 1)
              _other -> 0
            end
          end
        end
    }
  end

  defp returns_plot(changes) do
    sorted = Enum.sort_by(changes, &(-&1.returned))

    %{
      kind: "share",
      views: ["bar"],
      names: Enum.map(sorted, & &1.change),
      vals: Enum.map(sorted, & &1.returned)
    }
  end

  defp ask_plot,
    do: %{
      kind: "xy",
      views: ["bar", "scatter"],
      x: %{name: gettext("questions asked"), integer: true},
      y: %{name: gettext("median answer, min"), log: true},
      markY: 60,
      markLabel: gettext("1 h"),
      points: [],
      bar: %{names: [], vals: []}
    }

  defp spec_plot,
    do: %{
      kind: "hbars",
      views: ["stacked bar"],
      integer: true,
      colors: ["--c5", "--c4"],
      cats: [],
      names: [gettext("SCRs"), gettext("tasks rewritten after start")],
      matrix: [[], []]
    }

  defp lane_plot(days),
    do: %{
      kind: "lines",
      views: ["lines", "bars"],
      cats: cats(days),
      axes: [%{name: gettext("seconds")}],
      series: [
        %{name: gettext("lane setup p50"), data: Enum.map(days, &q(&1.lane_setup, :p50))},
        %{
          name: gettext("lane setup p90"),
          dash: true,
          data: Enum.map(days, &q(&1.lane_setup, :p90))
        },
        %{name: gettext("compile p50"), data: Enum.map(days, &q(&1.compile, :p50))},
        %{name: gettext("compile p90"), dash: true, data: Enum.map(days, &q(&1.compile, :p90))}
      ]
    }

  defp q(%{} = figure, key), do: round(figure[key])
  defp q(_not_collected, _key), do: nil

  defp share(reds, cause), do: Delivery.share(reds, cause)

  defp returns([]), do: nil

  defp returns(changes),
    do: Format.decimal(Enum.sum_by(changes, & &1.returned) / length(changes), 1)

  defp tokens_per_task(week) do
    tokens = Enum.sum_by(week.models, fn {_m, v} -> v.tokens || 0 end)

    with n when is_number(n) and n > 0 <- week.per_day do
      gettext("%{amount}k", amount: round(tokens / (n * 7) / 1000))
    else
      _none -> nil
    end
  end

  defp first(%{total: total, first: first}) when total > 0, do: Format.percent(first / total)
  defp first(_first_pass), do: nil

  attr(:id, :string, required: true)
  attr(:label, :string, required: true)
  attr(:tip, :string, required: true)
  attr(:value, :any, required: true)
  attr(:sub, :any, default: nil)
  attr(:class, :any, default: nil)
  slot(:s)

  defp kpi(assigns) do
    ~H"""
    <div class={["kpi", @class]} data-figure={@id}>
      <div class="l">{@label}<Parts.tip text={@tip} /></div>
      <div class="v">
        <%= if @value in [:not_collected, nil, false] do %>
          <Parts.miss />
        <% else %>
          {@value}
        <% end %>
      </div>
      <div class="s">{@sub}{render_slot(@s)}</div>
    </div>
    """
  end

  @impl Phoenix.LiveView
  def render(assigns) do
    ~H"""
    <Layouts.app
      locale={@locale}
      address={@locale_address}
      page="Delivery"
      path="/delivery"
      project={@project}
      projects={@projects}
      range={@range}
    >
      <p :if={@delivery == nil} class="muted" id="delivery-loading">
        {gettext("Loading the events for this period.")}
      </p>
      <%= if @delivery do %>
        <div class="kpis wide">
          <.kpi
            id="lead-time"
            label={gettext("Lead time, approval to landed")}
            tip={gettext("How long approved work usually takes to reach the main version.")}
            value={with %{p50: m} <- @week.lead, do: lead(m)}
            sub={
              case @week.lead do
                %{p90: m} -> gettext("median, last 7 days; p90 %{lead}", lead: lead(m))
                _none -> gettext("median, last 7 days")
              end
            }
          />
          <.kpi
            id="landed-per-day"
            label={gettext("Tasks landed per day")}
            tip={gettext("How many tasks join the main version on an average day.")}
            value={is_number(@week.per_day) && Format.decimal(@week.per_day, 1)}
            sub={gettext("last 7 days")}
          />
          <.kpi
            id="first-pass"
            label={gettext("First pass")}
            tip={gettext("Share of attempts accepted without any rework.")}
            value={first(@delivery.first_pass)}
            sub={gettext("attempts green on their first run")}
          />
          <.kpi
            id="real-reds"
            class={(share(@delivery.reds, "defect") || 0) > 0.4 && "warn"}
            label={gettext("Reds that were real")}
            tip={gettext("Share of failed checks that found a real mistake in the work.")}
            value={share(@delivery.reds, "defect") && Format.percent(share(@delivery.reds, "defect"))}
            sub={
              ngettext("%{count} red in 14 days", "%{count} reds in 14 days", @delivery.reds.total)
            }
          />
          <.kpi
            id="false-reds"
            label={gettext("False reds")}
            tip={
              gettext(
                "Checks that failed through no fault of the work itself; they cost time and nothing more."
              )
            }
            value={share(@delivery.reds, "false") && Format.percent(share(@delivery.reds, "false"))}
            sub={gettext("passed on rerun, no change")}
          />
          <.kpi
            id="returns"
            label={gettext("Train returns per change")}
            tip={gettext("How often an improvement was sent back for a fix before it was accepted.")}
            value={returns(@changes)}
            sub={gettext("entries sent back from a batch")}
          />
          <.kpi
            id="tokens-per-task"
            label={gettext("Tokens per landed task")}
            tip={gettext("How much AI work one accepted task took on average.")}
            value={tokens_per_task(@week)}
            sub={gettext("all models, last 7 days")}
          />
          <.kpi
            id="questions"
            label={gettext("Questions per change")}
            tip={gettext("How many questions an improvement raised on average.")}
            value={:not_collected}
          >
            <:s>{gettext("median answer")} <Parts.miss /></:s>
          </.kpi>
          <.kpi
            id="scrs"
            label={gettext("SCRs per change")}
            tip={gettext("How often the plan of an improvement had to change on the way.")}
            value={:not_collected}
          >
            <:s><Parts.miss /> {gettext("tasks rewritten after start")}</:s>
          </.kpi>
          <.kpi
            id="lane-setup"
            label={gettext("Lane setup")}
            tip={gettext("How long it takes to prepare a workplace for a task.")}
            value={with %{p50: s} <- @delivery.lane_setup, do: Format.seconds(s)}
            sub={gettext("time lane.new takes, median")}
          />
        </div>

        <div class="two">
          <Chart.panel
            id="dFlow"
            title={gettext("Flow: tasks landed and lead time")}
            sub={gettext("lead time from the approving commit to the last landing")}
            tip={
              gettext(
                "How fast approved work reaches the main version of the product, and what slows it down: failed checks, returns for rework and preparation time. These figures show whether the work speeds up or slows down over time."
              )
            }
            plot={@plots.flow}
            chart="chart tall"
          />
          <Chart.panel
            id="dReds"
            title={gettext("Reds by cause")}
            sub={gettext("per day; flaky = passed on rerun of the same tree")}
            tip={
              gettext(
                "Why checks failed each day: a real mistake in the work, or a cause outside it such as a flaky test, an overloaded machine or a lost run."
              )
            }
            plot={@plots.reds}
            chart="chart tall"
          />
        </div>

        <div class="three">
          <Chart.panel
            id="dTok"
            title={gettext("Tokens per landed task, by model")}
            sub={gettext("thousands, per day")}
            tip={gettext("How much AI work one accepted task took each day, per AI model.")}
            plot={@plots.tokens}
          />
          <Chart.panel
            id="dReturns"
            title={gettext("Returns from the train")}
            sub={gettext("per change")}
            tip={
              gettext("How many times each improvement was sent back from a landing batch for a fix.")
            }
            plot={@plots.returns}
          />
          <Chart.panel
            id="dAsk"
            title={gettext("Questions and how fast they are answered") <> "†"}
            sub={gettext("per change, with the median answer")}
            tip={
              gettext(
                "How many questions each improvement raised and how long they waited for an answer."
              )
            }
            plot={@plots.ask}
          />
        </div>

        <div class="two">
          <Chart.panel
            id="dSpec"
            title={gettext("Spec quality") <> "†"}
            sub={gettext("SCRs and tasks rewritten after the first lane started")}
            tip={
              gettext("How often the plan of an improvement had to change after work on it began.")
            }
            plot={@plots.spec}
          />
          <Chart.panel
            id="dLane"
            title={
              gettext("Lane setup and compile") <>
                if(@delivery.lane_setup == :not_collected, do: "†", else: "")
            }
            sub={
              gettext(
                "setup = worktree, deps and _build copy, session hook; compile from the compile step"
              )
            }
            tip={
              gettext(
                "How long it takes to prepare a workplace for a task, and to build the program before checking it."
              )
            }
            plot={@plots.lane}
          />
        </div>

        <div class="panel" id="per-change">
          <div class="ph">
            <h2>{gettext("Per change")}</h2>
            <span class="sub">{gettext("changes with a landed task")}</span>
          </div>
          <p :if={@changes == []} class="muted empty">{gettext("No task landed in this range.")}</p>
          <div :if={@changes != []} class="tbl">
            <table class="t">
              <thead>
                <tr>
                  <th>{gettext("Change")}</th>
                  <th>{gettext("Repo")}</th>
                  <th class="num">{gettext("Lead time")}</th>
                  <th class="num">{gettext("Tasks")}</th>
                  <th class="num">{gettext("First pass")}</th>
                  <th class="num">{gettext("Returns")}</th>
                  <th class="num">{gettext("Real reds")}</th>
                  <th class="num">{gettext("False reds")}</th>
                  <th class="num">{gettext("Questions")}</th>
                  <th class="num">{gettext("Answer p50")}</th>
                  <th class="num">{gettext("SCRs")}</th>
                  <th class="num">{gettext("Rewritten")}</th>
                  <th class="num">{gettext("Tokens / task")}</th>
                </tr>
              </thead>
              <tbody>
                <tr :for={c <- @changes} data-change={c.change}>
                  <td><code>{c.change}</code></td>
                  <td>{@repos[c.change] || "-"}</td>
                  <td class="num lead">
                    <%= if c.lead_min do %>
                      {lead(c.lead_min)}
                    <% else %>
                      <Parts.miss />
                    <% end %>
                  </td>
                  <td class="num landed">{c.landed}</td>
                  <td class="num first">
                    <%= if v = first(c.first_pass) do %>
                      {v}
                    <% else %>
                      <Parts.miss />
                    <% end %>
                  </td>
                  <td class="num returns">{c.returned}</td>
                  <td :for={_n <- 1..7} class="num"><Parts.miss /></td>
                </tr>
              </tbody>
            </table>
          </div>
        </div>
      <% end %>
    </Layouts.app>
    """
  end
end
