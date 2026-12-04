defmodule LagrangeConsoleWeb.GatesLive do
  @moduledoc """
  Gates (`monitoring-console/FR-004`): per host and step in the chosen
  range, its runs, outcomes, cost and catches, the time saved by cache and
  skips, the check hours of the last 14 days, and the failed runs newest
  first, 25 to a page. The figures are read on the connected mount only.
  """
  use LagrangeConsoleWeb, :live_view

  alias Lagrange.Observability
  alias LagrangeConsole.{GateSteps, Projects, Reads, Waits, Work}
  alias LagrangeConsoleWeb.{Chart, LivePage, Parts, Scope}

  @per_page 25
  @days 14

  @impl Phoenix.LiveView
  def mount(_params, _session, socket), do: {:ok, LivePage.watch(socket, [])}

  @impl Phoenix.LiveView
  def handle_params(params, _uri, socket) do
    page =
      case Integer.parse(params["page"] || "") do
        {n, ""} when n > 1 -> n
        _other -> 1
      end

    {:noreply, socket |> assign(page: page) |> load()}
  end

  @impl Phoenix.LiveView
  def handle_info(message, socket) do
    case LivePage.message(message, socket) do
      {:reload, socket} -> {:noreply, load(socket)}
      {:wait, socket} -> {:noreply, socket}
    end
  end

  defp load(socket) do
    hosts = Map.new(Reads.sources(), &{&1.id, &1.name})
    states = Reads.states(Work.kinds() ++ ["openspec.change"])

    socket
    |> assign(
      hosts: hosts,
      states: states,
      projects: Work.projects(states, socket.assigns.seen)
    )
    |> figures(connected?(socket))
  end

  defp figures(socket, false),
    do: assign(socket, gates: nil, failed: [], failed_count: 0, pages: 1)

  defp figures(socket, true) do
    %{range: seconds, project: project, hosts: hosts} = socket.assigns
    {failed, gates} = Map.pop(GateSteps.build(Reads.gate_steps(seconds, project), hosts), :failed)
    pages = max(div(length(failed) + @per_page - 1, @per_page), 1)
    page = min(socket.assigns.page, pages)
    steps = by_step(gates.steps)

    assign(socket,
      gates: gates,
      totals: totals(gates),
      green: green(socket.assigns.states),
      multi: gates.steps |> Enum.map(& &1.host) |> Enum.uniq() |> length() > 1,
      plots: %{
        time: time_plot(steps),
        value: value_plot(steps),
        daily: daily_plot(project, hosts),
        outcome: outcome_plot(steps),
        dur: dur_plot(steps),
        queue: queue_plot(steps)
      },
      queue_missing: Enum.all?(gates.steps, &(&1.wait == :not_collected)),
      failed: Enum.slice(failed, (page - 1) * @per_page, @per_page),
      failed_count: length(failed),
      page: page,
      pages: pages
    )
  end

  defp totals(gates) do
    cpu = for %{cpu: c} <- gates.steps, is_number(c), do: c

    %{
      runs: Enum.sum_by(gates.steps, & &1.runs),
      ran: Enum.sum_by(gates.steps, &ran/1),
      cpu: if(cpu == [], do: :not_collected, else: Enum.sum(cpu)),
      saved_share: if(gates.saved + gates.wall > 0, do: gates.saved / (gates.saved + gates.wall))
    }
  end

  defp ran(step), do: step.runs - step.cached - step.unaffected

  defp green(states) do
    case for({{_source, "precommit"}, s} <- Work.medians(states), do: s) do
      [] -> :not_collected
      list -> Waits.quantile(list, 0.5)
    end
  end

  defp by_step(steps) do
    steps
    |> Enum.group_by(& &1.step)
    |> Enum.map(fn {name, rows} ->
      top = Enum.max_by(rows, & &1.runs)
      sum = fn key -> Enum.sum_by(rows, &Map.fetch!(&1, key)) end
      alone = sum.(:alone)
      wall = sum.(:wall)

      %{
        name: name,
        runs: sum.(:runs),
        passed: sum.(:passed),
        failed: sum.(:failed),
        cached: sum.(:cached),
        unaffected: sum.(:unaffected),
        wall: wall,
        alone: alone,
        per_catch: if(alone > 0, do: wall / 60 / alone),
        p50: top.p50,
        p95: top.p95,
        wait: if(top.wait == :not_collected, do: nil, else: top.wait)
      }
    end)
    |> Enum.sort_by(& &1.wall, :desc)
  end

  defp time_plot(steps),
    do: %{
      kind: "share",
      views: ["treemap", "bar", "ring"],
      fmt: "min",
      names: Enum.map(steps, & &1.name),
      vals: Enum.map(steps, &round(&1.wall / 60))
    }

  defp value_plot(steps),
    do: %{
      kind: "xy",
      views: ["scatter", "bar"],
      labels: true,
      x: %{name: gettext("wall minutes"), log: true},
      y: %{name: gettext("failures caught"), integer: true},
      points:
        for s <- steps do
          minutes = max(1, round(s.wall / 60))

          %{
            x: minutes,
            y: s.alone,
            name: s.name,
            size: 6 + :math.sqrt(s.runs) * 1.4,
            tip:
              gettext("%{minutes} · %{caught} failures caught · %{runs} runs",
                minutes: Format.minutes(s.wall),
                caught: s.alone,
                runs: s.runs
              )
          }
        end,
      bar: %{
        names: Enum.map(steps, & &1.name),
        vals: Enum.map(steps, &if(&1.per_catch, do: round(&1.per_catch), else: 0)),
        fmt: "min",
        labels:
          Enum.map(steps, fn s ->
            if s.per_catch,
              do: gettext("%{count} min/catch", count: round(s.per_catch)),
              else: "-"
          end)
      }
    }

  defp daily_plot(project, hosts) do
    today = Date.utc_today()
    days = for i <- (@days - 1)..0//-1, do: Date.add(today, -i)

    hours =
      days
      |> Task.async_stream(
        fn day ->
          from = DateTime.new!(day, ~T[00:00:00])

          gates =
            GateSteps.build(
              Observability.gate_steps(
                {from, DateTime.add(from, 86_400)},
                Projects.query(project)
              ),
              hosts
            )

          {Float.round(gates.wall / 3600, 1), Float.round(gates.saved / 3600, 1)}
        end,
        timeout: :infinity
      )
      |> Enum.map(fn {:ok, pair} -> pair end)

    %{
      kind: "stacked",
      views: ["stacked bar", "area", "100%"],
      fmt: "h",
      colors: ["--c3", "--c2"],
      cats: Enum.map(days, &Format.date/1),
      names: [gettext("ran"), gettext("saved by cache or skip")],
      matrix: [Enum.map(hours, &elem(&1, 0)), Enum.map(hours, &elem(&1, 1))]
    }
  end

  defp outcome_plot(steps),
    do: %{
      kind: "hbars",
      views: ["100%", "stacked bar"],
      integer: true,
      colors: ["--ok", "--crit", "--c2", "--faint"],
      cats: Enum.map(steps, & &1.name),
      names: [gettext("passed"), gettext("failed"), gettext("cached"), gettext("unaffected")],
      matrix: for(k <- [:passed, :failed, :cached, :unaffected], do: Enum.map(steps, & &1[k]))
    }

  defp dur_plot(steps),
    do: %{
      kind: "dur",
      views: ["p50 / p95"],
      names: Enum.map(steps, & &1.name),
      samples: Enum.map(steps, fn _s -> [] end),
      p50: Enum.map(steps, & &1.p50),
      p95: Enum.map(steps, & &1.p95)
    }

  defp queue_plot(steps),
    do: %{
      kind: "hbars",
      views: ["stacked bar", "100%"],
      fmt: "s",
      colors: ["--warn", "--c1"],
      cats: Enum.map(steps, & &1.name),
      names: [gettext("waiting for a slot"), gettext("running")],
      matrix: [Enum.map(steps, &(&1.wait || 0)), Enum.map(steps, &(&1.p50 || 0))]
    }

  defp range_name(seconds),
    do: Enum.find_value(Scope.ranges(), "", fn {name, s} -> s == seconds && Parts.tick(name) end)

  defp outcomes(s),
    do:
      gettext("%{passed} passed · %{failed} failed · %{cached} cached · %{unaffected} unaffected",
        passed: s.passed,
        failed: s.failed,
        cached: s.cached,
        unaffected: s.unaffected
      )

  defp bar(n, s, color),
    do: "width:#{Float.round(n / max(s.runs, 1) * 100, 1)}%;background:var(#{color})"

  defp cores(%{cpu: cpu, wall: wall}) when is_number(cpu) and wall > 0,
    do: Format.decimal(cpu / wall, 1)

  defp cores(_step), do: nil

  @impl Phoenix.LiveView
  def render(assigns) do
    ~H"""
    <Layouts.app
      locale={@locale}
      address={@locale_address}
      page="Gates"
      path="/gates"
      project={@project}
      projects={@projects}
      range={@range}
    >
      <p :if={@gates == nil} class="muted" id="gates-loading">
        {gettext("Loading the quality checks for this period.")}
      </p>
      <%= if @gates do %>
        <div class="kpis">
          <div class="kpi" data-figure="runs">
            <div class="l">
              {gettext("Step runs, %{range}", range: range_name(@range))}<Parts.tip text={
                gettext("How many times a check stage ran in this period.")
              } />
            </div>
            <div class="v">{@totals.runs}</div>
            <div class="s">
              {ngettext(
                "%{count} ran, the rest cached or skipped",
                "%{count} ran, the rest cached or skipped",
                @totals.ran
              )}
            </div>
          </div>
          <div class="kpi" data-figure="wall">
            <div class="l">
              {gettext("Wall time")}<Parts.tip text={
                gettext("How long all check stages took together in this period.")
              } />
            </div>
            <div class="v">{Format.hours(@gates.wall / 3600)}</div>
            <div class="s">{gettext("sum over all steps")}</div>
          </div>
          <div class="kpi" data-figure="cpu">
            <div class="l">
              {gettext("CPU time")}<Parts.tip text={
                gettext(
                  "How long the processors worked on the checks; it can be more than the wall time when a check uses several cores."
                )
              } />
            </div>
            <div class="v">
              <%= if @totals.cpu == :not_collected do %>
                <Parts.miss />
              <% else %>
                {Format.hours(@totals.cpu / 3600)}
              <% end %>
            </div>
            <div class="s">{gettext("comes with record-each-gate-steps-cpu-time")}</div>
          </div>
          <div class="kpi ok" data-figure="saved">
            <div class="l">
              {gettext("Saved")}<Parts.tip text={
                gettext(
                  "Time the checks did not spend, because an earlier result could be reused or a stage was not needed."
                )
              } />
            </div>
            <div class="v">{Format.hours(@gates.saved / 3600)}</div>
            <div class="s">
              {gettext("%{share} of check time by cache or skip",
                share: Format.percent(@totals.saved_share)
              )}
            </div>
          </div>
          <div class="kpi warn" data-figure="caught">
            <div class="l">
              {gettext("Failures caught")}<Parts.tip text={
                gettext(
                  "Problems that only one stage found; a stage that never finds anything alone may not be needed."
                )
              } />
            </div>
            <div class="v">{@gates.catches}</div>
            <div class="s">{gettext("before the change reached main")}</div>
          </div>
          <div class="kpi" data-figure="green">
            <div class="l">
              {gettext("Per green commit")}<Parts.tip text={
                gettext("How long the full check of one commit usually takes when it passes.")
              } />
            </div>
            <div class="v">
              <%= if @green == :not_collected do %>
                <Parts.miss />
              <% else %>
                {gettext("%{amount} min", amount: Format.decimal(@green / 60, 1))}
              <% end %>
            </div>
            <div class="s">{gettext("wall time of precommit")}</div>
          </div>
        </div>

        <div class="three">
          <Chart.panel
            id="gTime"
            title={gettext("Where check time goes")}
            tip={
              gettext(
                "The automatic quality checks every change passes before it is accepted: how long they take, how often they fail and which problems each one finds. Checks that cost much time and catch nothing are the ones to speed up."
              )
            }
            plot={@plots.time}
          />
          <Chart.panel
            id="gValue"
            title={gettext("Time against catches")}
            sub={gettext("size = runs")}
            tip={
              gettext(
                "Each check stage by the minutes it took and the problems only it found. A stage far right and low costs much and catches little."
              )
            }
            plot={@plots.value}
          />
          <Chart.panel
            id="gDaily"
            title={gettext("Check hours per day: ran and saved")}
            tip={
              gettext(
                "Hours the checks ran each day of the last 14, and the hours cache and skips spared them."
              )
            }
            plot={@plots.daily}
          />
        </div>

        <div class="panel" id="steps">
          <div class="ph">
            <h2>{gettext("Steps")}</h2>
            <Parts.tip text={
              gettext(
                "Each check stage: how often it ran and how it ended, how long it waited and ran, its share of all check time and the problems only it caught."
              )
            } />
            <span class="sub">
              {gettext("last %{range}, by time spent", range: range_name(@range))}
            </span>
          </div>
          <div class="tbl">
            <table class="t">
              <thead>
                <tr>
                  <th>{gettext("Step")}</th>
                  <th class="num">{gettext("Runs")}</th>
                  <th>{gettext("passed · failed · cached · unaffected")}</th>
                  <th class="num">{gettext("Failed")}</th>
                  <th class="num">{gettext("Queue p50")}</th>
                  <th class="num">{gettext("Run p50")}</th>
                  <th class="num">{gettext("p95")}</th>
                  <th class="num">{gettext("From cache")}</th>
                  <th class="num">{gettext("Time")}</th>
                  <th class="num">{gettext("Share of time")}</th>
                  <th class="num">{gettext("Sole catches")}</th>
                  <th class="num">{gettext("Min per catch")}</th>
                  <th class="num">{gettext("Cores")}</th>
                  <th class="num">{gettext("Peak MB")}</th>
                </tr>
              </thead>
              <tbody>
                <tr :for={s <- @gates.steps} data-step={s.step} data-host={s.host}>
                  <td><code>{s.step}</code><span :if={@multi} class="muted"> · {s.host}</span></td>
                  <td class="num runs">{s.runs}</td>
                  <td class="outcomes" title={outcomes(s)}>
                    <span class="ocb">
                      <i style={bar(s.passed, s, "--ok")}></i><i style={bar(s.failed, s, "--crit")}></i><i style={
                        bar(s.cached, s, "--c2")
                      }></i><i style={bar(s.unaffected, s, "--faint")}></i>
                    </span>
                  </td>
                  <td class={["num fail-share", s.fail_share > 0.1 && "hi"]}>
                    {Format.percent(s.fail_share)}
                  </td>
                  <td class="num wait">
                    <%= if s.wait == :not_collected do %>
                      <Parts.miss />
                    <% else %>
                      {Format.seconds_fraction(s.wait)}
                    <% end %>
                  </td>
                  <td class="num">{Format.seconds_fraction(s.p50)}</td>
                  <td class="num">{Format.seconds_fraction(s.p95)}</td>
                  <td class="num">{Format.percent(s.cache_share)}</td>
                  <td class="num">{Format.minutes(s.wall)}</td>
                  <td class="num share">{Format.percent(s.share)}</td>
                  <td class="num alone">{s.alone}</td>
                  <td class="num per-catch">
                    {if s.per_catch, do: Format.minutes(s.per_catch * 60), else: "-"}
                  </td>
                  <td class="num cpu">
                    <%= if c = cores(s) do %>
                      {c}
                    <% else %>
                      <Parts.miss />
                    <% end %>
                  </td>
                  <td class="num mem">
                    <%= if s.peak_mb == :not_collected do %>
                      <Parts.miss />
                    <% else %>
                      {round(s.peak_mb)}
                    <% end %>
                  </td>
                </tr>
              </tbody>
            </table>
          </div>
          <p :if={@gates.steps == []} class="muted empty">{gettext("No check ran in this range.")}</p>
        </div>

        <div class="three">
          <Chart.panel
            id="gOutcome"
            title={gettext("Outcome per step")}
            tip={
              gettext(
                "How each stage's runs ended: passed, failed, reused from the cache, or not needed for the change."
              )
            }
            plot={@plots.outcome}
            chart="chart tall"
          />
          <Chart.panel
            id="gateDur"
            title={gettext("Duration per step")}
            tip={
              gettext(
                "How long one run of each stage takes: the usual time and the slow end, 95 runs in 100 being faster."
              )
            }
            plot={@plots.dur}
            chart="chart tall"
          />
          <Chart.panel
            id="gQueue"
            title={
              if @queue_missing,
                do: gettext("Queue and run time per step") <> "†",
                else: gettext("Queue and run time per step")
            }
            sub={gettext("median seconds")}
            tip={
              gettext(
                "How long a stage waits for a free slot on the machine before it starts, against how long it then runs."
              )
            }
            plot={@plots.queue}
            chart="chart tall"
          />
        </div>

        <div class="panel" id="failed">
          <div class="ph">
            <h2>{gettext("Failed runs")}</h2><span class="sub">{gettext("%{count} · newest first",
              count: @failed_count
            )}</span>
          </div>
          <ul class="rows">
            <li
              :for={f <- @failed}
              data-failed
              data-step={f.data["step"]}
              data-at={DateTime.to_iso8601(f.at)}
            >
              <span class="grow"><code>{f.data["step"]}</code>
              · {f.change || "-"} · {@hosts[f.source_id]}</span>
              <span class="num">{Format.day(f.at)}</span>
            </li>
          </ul>
          <p :if={@failed == []} class="muted empty">{gettext("No check failed in this range.")}</p>
          <nav :if={@pages > 1} class="pager" data-pager>
            <.link :if={@page > 1} patch={~p"/gates?#{%{page: @page - 1}}"} rel="prev">
              {gettext("Newer")}
            </.link>
            <span class="num">{gettext("page %{page} of %{pages}", page: @page, pages: @pages)}</span>
            <.link :if={@page < @pages} patch={~p"/gates?#{%{page: @page + 1}}"} rel="next">
              {gettext("Older")}
            </.link>
          </nav>
        </div>
      <% end %>
    </Layouts.app>
    """
  end
end
