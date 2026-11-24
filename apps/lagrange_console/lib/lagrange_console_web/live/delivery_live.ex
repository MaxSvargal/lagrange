defmodule LagrangeConsoleWeb.DeliveryLive do
  @moduledoc """
  Delivery (`monitoring-console/FR-011`): how work flows from approval to
  main in the chosen range, from `LagrangeConsole.Delivery`; a figure the
  events do not hold reads `not collected`. The figures are read on the
  connected mount only.
  """
  use LagrangeConsoleWeb, :live_view

  alias LagrangeConsole.{Delivery, Reads, Work}
  alias LagrangeConsoleWeb.{LivePage, Parts}

  @colors %{
    "defect" => "--crit",
    "flaky" => "--c4",
    "overload" => "--warn",
    "environment" => "--c5",
    "drift" => "--c3",
    "lost" => "--faint"
  }
  @palette ~w(--c1 --c2 --c3 --c4 --c5 --c6)

  @impl Phoenix.LiveView
  def mount(_params, _session, socket), do: {:ok, LivePage.watch(socket, [])}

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
    projects =
      Work.projects(
        Reads.states(Work.kinds() ++ ["openspec.change"]),
        socket.assigns.seen
      )

    socket |> assign(:projects, projects) |> figures(connected?(socket))
  end

  defp figures(socket, false), do: assign(socket, :delivery, nil)

  defp figures(socket, true) do
    {_name, seconds} = socket.assigns.range
    now = DateTime.utc_now()
    events = Reads.events(Delivery.kinds(), seconds, socket.assigns.project, steps: :per_run)
    delivery = Delivery.build(events, {DateTime.add(now, -seconds), now})
    models = delivery.models |> Map.keys() |> Enum.sort()

    assign(socket,
      delivery: delivery,
      causes: Enum.filter(Delivery.causes(), &Map.has_key?(delivery.reds.causes, &1)),
      models: models,
      model_colors: models |> Enum.with_index() |> Map.new(fn {m, i} -> {m, color(i)} end)
    )
  end

  defp color(i), do: Enum.at(@palette, rem(i, length(@palette)))

  defp lead_p90(%{p90: m}), do: gettext("p90 %{age}", age: Format.duration(m * 60))
  defp lead_p90(_lead), do: gettext("from task_landed events")

  defp cause("defect"), do: gettext("defect")
  defp cause("flaky"), do: gettext("flaky")
  defp cause("overload"), do: gettext("overload")
  defp cause("environment"), do: gettext("environment")
  defp cause("drift"), do: gettext("drift")
  defp cause("lost"), do: gettext("lost")
  defp cause(other), do: other

  defp returns(changes) when is_list(changes) and changes != [],
    do: Format.decimal(Enum.sum_by(changes, & &1.returned) / length(changes), 1)

  defp returns(_changes), do: :not_collected

  defp per_task(models) do
    case for({_m, %{per_task: n}} <- models, is_number(n), do: n) do
      [] -> :not_collected
      values -> Enum.sum(values)
    end
  end

  attr(:id, :string, required: true)
  attr(:label, :string, required: true)
  attr(:value, :any, required: true)
  attr(:sub, :string, default: nil)
  attr(:class, :string, default: nil)

  defp kpi(assigns) do
    ~H"""
    <div class={["kpi", @class]} data-figure={@id} title={hint(@id)}>
      <div class="l">{@label}</div>
      <p class="hint">{hint(@id)}</p>
      <div class="v">
        <%= if @value in [:not_collected, nil, false] do %>
          <Parts.miss />
        <% else %>
          {@value}
        <% end %>
      </div>
      <div :if={@sub} class="s">{@sub}</div>
    </div>
    """
  end

  defp hint("lead-time"),
    do: gettext("How long approved work usually takes to reach the main version.")

  defp hint("landed-per-day"),
    do: gettext("How many tasks join the main version on an average day.")

  defp hint("first-pass"), do: gettext("Share of attempts accepted without any rework.")

  defp hint("real-reds"),
    do: gettext("Share of failed checks that found a real mistake in the work.")

  defp hint("false-reds"),
    do:
      gettext(
        "Checks that failed through no fault of the work itself; they cost time and nothing more."
      )

  defp hint("returns"),
    do: gettext("How often an improvement was sent back for a fix before it was accepted.")

  defp hint("tokens-per-task"), do: gettext("How much AI work one accepted task took on average.")

  defp hint("questions"), do: gettext("How many questions an improvement raised on average.")

  defp hint("scrs"), do: gettext("How often the plan of an improvement had to change on the way.")

  defp hint("lane-setup"), do: gettext("How long it takes to prepare a workplace for a task.")

  defp hint("compile"),
    do: gettext("How long it takes to build the program before checking it.")

  attr(:days, :list, required: true)
  attr(:series, :list, required: true)
  attr(:colors, :map, required: true)
  attr(:label, :string, required: true)

  defp stack(assigns) do
    n = max(length(assigns.days), 1)
    top = assigns.days |> Enum.map(&Enum.sum(Map.values(elem(&1, 1)))) |> Enum.max(fn -> 0 end)
    step = 1000 / n

    bars =
      for {{day, values}, i} <- Enum.with_index(assigns.days) do
        {rects, _y} =
          Enum.flat_map_reduce(assigns.series, 180, fn s, y ->
            h = if top > 0, do: Map.get(values, s, 0) * 170 / top, else: 0
            {[%{series: s, y: y - h, h: h, value: Map.get(values, s, 0)}], y - h}
          end)

        %{x: i * step + step * 0.2, w: step * 0.6, day: day, rects: rects}
      end

    assigns = assign(assigns, bars: bars, top: top)

    ~H"""
    <svg class="stack" viewBox="0 0 1000 200" role="img" aria-label={@label}>
      <g :for={b <- @bars} data-day={Date.to_iso8601(b.day)}>
        <rect
          :for={r <- b.rects}
          :if={r.h > 0}
          x={b.x}
          y={r.y}
          width={b.w}
          height={r.h}
          fill={"var(#{@colors[r.series]})"}
        >
          <title>{Format.date(b.day)} · {r.series}: {r.value}</title>
        </rect>
        <text x={b.x} y="196" class="axis">{Format.date(b.day)}</text>
      </g>
      <text x="4" y="12" class="axis">{gettext("max %{count}", count: @top)}</text>
    </svg>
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
    >
      <:lead>
        {gettext(
          "How fast approved work reaches the main version of the product, and what slows it down: failed checks, returns for rework and preparation time. These figures show whether the work speeds up or slows down over time."
        )}
      </:lead>
      <div class="filters">
        <label>{gettext("Range")}</label>
        <Parts.ranges path="/delivery" range={elem(@range, 0)} ranges={LivePage.ranges()} />
      </div>
      <p :if={@delivery == nil} class="muted" id="delivery-loading">
        {gettext("Loading the events for this period.")}
      </p>
      <%= if @delivery do %>
        <div class="kpis wide">
          <.kpi
            id="lead-time"
            label={gettext("Lead time, approval to landed")}
            value={with %{p50: m} <- @delivery.lead, do: Format.duration(m * 60)}
            sub={lead_p90(@delivery.lead)}
          />
          <.kpi
            id="landed-per-day"
            label={gettext("Tasks landed per day")}
            value={
              is_number(@delivery.per_day) &&
                Format.decimal(@delivery.per_day, 1)
            }
            sub={gettext("from task_landed events")}
          />
          <.kpi
            id="first-pass"
            label={gettext("First pass")}
            value={
              @delivery.first_pass.total > 0 &&
                Format.percent(@delivery.first_pass.first / @delivery.first_pass.total)
            }
            sub={ngettext("%{count} attempt", "%{count} attempts", @delivery.first_pass.total)}
          />
          <.kpi
            id="real-reds"
            label={gettext("Reds that were real")}
            value={
              Delivery.share(@delivery.reds, "defect") &&
                Format.percent(Delivery.share(@delivery.reds, "defect"))
            }
            sub={ngettext("%{count} red", "%{count} reds", @delivery.reds.total)}
          />
          <.kpi
            id="false-reds"
            label={gettext("False reds")}
            value={
              Delivery.share(@delivery.reds, "false") &&
                Format.percent(Delivery.share(@delivery.reds, "false"))
            }
            sub={gettext("flaky or overload")}
          />
          <.kpi
            id="returns"
            label={gettext("Train returns per change")}
            value={returns(@delivery.changes)}
          />
          <.kpi
            id="tokens-per-task"
            label={gettext("Tokens per landed task")}
            value={with n when is_number(n) <- per_task(@delivery.models), do: Format.tokens(n)}
          />
          <.kpi id="questions" label={gettext("Questions per change")} value={:not_collected} />
          <.kpi
            id="scrs"
            label={gettext("SCRs per change")}
            value={:not_collected}
            sub={gettext("and tasks rewritten after start")}
          />
          <.kpi
            id="lane-setup"
            label={gettext("Lane setup")}
            value={with %{p50: s} <- @delivery.lane_setup, do: Format.seconds(s)}
            sub={gettext("lane.new, median")}
          />
          <.kpi
            id="compile"
            label={gettext("Compile")}
            value={with %{p50: s} <- @delivery.compile, do: Format.seconds(s)}
            sub={gettext("compile step, median")}
          />
        </div>

        <div class="two">
          <div class="panel" id="reds">
            <div class="ph">
              <h2>{gettext("Reds by cause")}</h2><span class="sub">{gettext(
                "per day; flaky = passed on rerun of the same tree"
              )}</span>
            </div>
            <div class="legend">
              <span :for={c <- @causes} data-series={c}><i style={"background:var(#{colors()[c]})"}></i>{cause(
                c
              )} {@delivery.reds.causes[
                c
              ]}</span>
            </div>
            <.stack
              :if={@causes != []}
              days={Enum.map(@delivery.days, &{&1.day, &1.reds.causes})}
              series={@causes}
              colors={colors()}
              label={gettext("reds per day by cause")}
            />
            <p :if={@causes == []} class="muted">
              {gettext("No check failed in this period. That is good.")}
            </p>
          </div>
          <div class="panel" id="tokens">
            <div class="ph">
              <h2>{gettext("Tokens by model")}</h2><span class="sub">{gettext(
                "per day, from agent usage"
              )}</span>
            </div>
            <div class="legend">
              <span :for={m <- @models} data-series={m}><i style={"background:var(#{@model_colors[m]})"}></i>{m}</span>
            </div>
            <.stack
              :if={@models != []}
              days={
                Enum.map(
                  @delivery.days,
                  &{&1.day, Map.new(&1.models, fn {m, v} -> {m, v.tokens} end)}
                )
              }
              series={@models}
              colors={@model_colors}
              label={gettext("tokens per day by model")}
            />
            <p :if={@models == []} class="muted">
              {gettext("The AI assistants did no recorded work in this period.")}
            </p>
          </div>
        </div>

        <div class="panel" id="setup">
          <div class="ph">
            <h2>{gettext("Lane setup and compile")}</h2><span class="sub">
              {gettext(
                "setup = worktree, deps and _build copy, session hook; compile from the compile step"
              )}
            </span>
          </div>
          <div class="tbl">
            <table class="t">
              <thead>
                <tr>
                  <th>{gettext("Day")}</th>
                  <th class="num">{gettext("Lane setup p50")}</th>
                  <th class="num">{gettext("p90")}</th>
                  <th class="num">{gettext("Compile p50")}</th>
                  <th class="num">{gettext("p90")}</th>
                </tr>
              </thead>
              <tbody>
                <tr :for={d <- @delivery.days} data-day={Date.to_iso8601(d.day)}>
                  <td>{Format.date(d.day)}</td>
                  <%= if d.lane_setup == :not_collected do %>
                    <td class="num lane" colspan="2"><Parts.miss /></td>
                  <% else %>
                    <td class="num lane">{Format.seconds(d.lane_setup.p50)}</td>
                    <td class="num lane">{Format.seconds(d.lane_setup.p90)}</td>
                  <% end %>
                  <%= if d.compile == :not_collected do %>
                    <td class="num compile" colspan="2"><Parts.miss /></td>
                  <% else %>
                    <td class="num compile">{Format.seconds(d.compile.p50)}</td>
                    <td class="num compile">{Format.seconds(d.compile.p90)}</td>
                  <% end %>
                </tr>
              </tbody>
            </table>
          </div>
        </div>

        <div class="panel" id="per-change">
          <div class="ph">
            <h2>{gettext("Per change")}</h2><span class="sub">{gettext("changes with a landed task")}</span>
          </div>
          <p :if={@delivery.changes in [:not_collected, []]} class="muted">
            {gettext(
              "No task was accepted into the main version in this period. If work was under way, it may be waiting; see the Waiting page."
            )}
          </p>
          <div :if={is_list(@delivery.changes) and @delivery.changes != []} class="tbl">
            <table class="t">
              <thead>
                <tr>
                  <th>{gettext("Change")}</th>
                  <th class="num">{gettext("Landed")}</th>
                  <th class="num">{gettext("Lead time")}</th>
                  <th class="num">{gettext("First pass")}</th>
                  <th class="num">{gettext("Returns")}</th>
                </tr>
              </thead>
              <tbody>
                <tr :for={c <- @delivery.changes} data-change={c.change}>
                  <td>{c.change}</td>
                  <td class="num landed">{c.landed}</td>
                  <td class="num lead">
                    <%= if c.lead_min do %>
                      {Format.duration(c.lead_min * 60)}
                    <% else %>
                      <Parts.miss />
                    <% end %>
                  </td>
                  <td class="num first">
                    <%= if c.first_pass.total > 0 do %>
                      {c.first_pass.first}/{c.first_pass.total}
                    <% else %>
                      <Parts.miss />
                    <% end %>
                  </td>
                  <td class="num returns">{c.returned}</td>
                </tr>
              </tbody>
            </table>
          </div>
        </div>
      <% end %>
    </Layouts.app>
    """
  end

  defp colors, do: @colors
end
