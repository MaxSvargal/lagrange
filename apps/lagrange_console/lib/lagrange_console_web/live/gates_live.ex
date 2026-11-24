defmodule LagrangeConsoleWeb.GatesLive do
  @moduledoc """
  Gates (`monitoring-console/FR-004`): per host and step in the chosen
  range, its runs, outcomes, cost and catches, the time saved by cache and
  skips, and the failed runs newest first, 25 to a page. The figures are
  read on the connected mount only.
  """
  use LagrangeConsoleWeb, :live_view

  alias LagrangeConsole.{GateSteps, Reads, Work}
  alias LagrangeConsoleWeb.{LivePage, Parts}

  @per_page 25

  @impl Phoenix.LiveView
  def mount(_params, _session, socket), do: {:ok, LivePage.watch(socket, [])}

  @impl Phoenix.LiveView
  def handle_params(params, _uri, socket) do
    page =
      case Integer.parse(params["page"] || "") do
        {n, ""} when n > 1 -> n
        _other -> 1
      end

    {:noreply, socket |> assign(range: LivePage.range(params), page: page) |> load()}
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

    socket
    |> assign(
      hosts: hosts,
      projects:
        Work.projects(
          Reads.states(Work.kinds() ++ ["openspec.change"]),
          socket.assigns.seen
        )
    )
    |> figures(connected?(socket))
  end

  defp figures(socket, false),
    do: assign(socket, gates: nil, failed: [], failed_count: 0, pages: 1)

  defp figures(socket, true) do
    {_name, seconds} = socket.assigns.range
    summary = Reads.gate_steps(seconds, socket.assigns.project)
    {failed, gates} = Map.pop(GateSteps.build(summary, socket.assigns.hosts), :failed)
    pages = max(div(length(failed) + @per_page - 1, @per_page), 1)
    page = min(socket.assigns.page, pages)

    assign(socket,
      gates: gates,
      failed: Enum.slice(failed, (page - 1) * @per_page, @per_page),
      failed_count: length(failed),
      page: page,
      pages: pages
    )
  end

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
    >
      <:lead>
        {gettext(
          "The automatic quality checks every change passes before it is accepted: how long they take, how often they fail and which problems each one finds. Checks that cost much time and catch nothing are the ones to speed up."
        )}
      </:lead>
      <div class="filters">
        <label>{gettext("Range")}</label>
        <Parts.ranges path="/gates" range={elem(@range, 0)} ranges={LivePage.ranges()} />
      </div>
      <p :if={@gates == nil} class="muted" id="gates-loading">
        {gettext("Loading the quality checks for this period.")}
      </p>
      <%= if @gates do %>
        <div class="kpis">
          <div class="kpi">
            <div class="l">{gettext("Step runs")}</div>
            <p class="hint">{gettext("How many times a check stage ran in this period.")}</p><div class="v">
              {Enum.sum(Enum.map(@gates.steps, & &1.runs))}
            </div>
          </div>
          <div class="kpi">
            <div class="l">{gettext("Wall time")}</div>
            <p class="hint">{gettext("How long all check stages took together in this period.")}</p><div class="v">
              {Format.minutes(@gates.wall)}
            </div><div class="s">
              {gettext("sum over all steps")}
            </div>
          </div>
          <div class="kpi ok">
            <div class="l">{gettext("Saved")}</div>
            <p class="hint">
              {gettext(
                "Time the checks did not spend, because an earlier result could be reused or a stage was not needed."
              )}
            </p><div class="v">{Format.minutes(@gates.saved)}</div><div class="s">
              {gettext("by cache or skip, at each step's median")}
            </div>
          </div>
          <div class="kpi warn">
            <div class="l">{gettext("Failures caught alone")}</div>
            <p class="hint">
              {gettext(
                "Problems that only one stage found; a stage that never finds anything alone may not be needed."
              )}
            </p><div class="v">
              {@gates.catches}
            </div>
          </div>
        </div>

        <div class="panel" id="steps">
          <div class="ph">
            <h2>{gettext("Steps")}</h2><span class="sub">{gettext("per host, by wall time")}</span>
          </div>
          <div class="tbl">
            <table class="t">
              <thead>
                <tr>
                  <th>{gettext("Host")}</th>
                  <th>{gettext("Step")}</th>
                  <th class="num">{gettext("Runs")}</th>
                  <th class="num">{gettext("Passed")}</th>
                  <th class="num">{gettext("Failed")}</th>
                  <th class="num">{gettext("Cached")}</th>
                  <th class="num">{gettext("Unaffected")}</th>
                  <th class="num">{gettext("Failure share")}</th>
                  <th class="num">{gettext("From cache")}</th>
                  <th class="num">{gettext("Slot wait p50")}</th>
                  <th class="num">{gettext("Run p50")}</th>
                  <th class="num">{gettext("p95")}</th>
                  <th class="num">{gettext("Wall")}</th>
                  <th class="num">{gettext("Share of time")}</th>
                  <th class="num">{gettext("CPU")}</th>
                  <th class="num">{gettext("Peak memory")}</th>
                  <th class="num">{gettext("Caught alone")}</th>
                  <th class="num">{gettext("Per catch")}</th>
                </tr>
              </thead>
              <tbody>
                <tr :for={s <- @gates.steps} data-step={s.step} data-host={s.host}>
                  <td>{s.host}</td>
                  <td><code>{s.step}</code></td>
                  <td class="num runs">{s.runs}</td>
                  <td class="num">{s.passed}</td>
                  <td class="num">{s.failed}</td>
                  <td class="num">{s.cached}</td>
                  <td class="num">{s.unaffected}</td>
                  <td class={["num fail-share", s.fail_share > 0.1 && "hi"]}>
                    {Format.percent(s.fail_share)}
                  </td>
                  <td class="num">{Format.percent(s.cache_share)}</td>
                  <td class="num wait">
                    <%= if s.wait == :not_collected do %>
                      <Parts.miss />
                    <% else %>
                      {Format.seconds_fraction(s.wait)}
                    <% end %>
                  </td>
                  <td class="num">{Format.seconds_fraction(s.p50)}</td>
                  <td class="num">{Format.seconds_fraction(s.p95)}</td>
                  <td class="num">{Format.minutes(s.wall)}</td>
                  <td class="num share">{Format.percent(s.share)}</td>
                  <td class="num cpu">
                    <%= if s.cpu == :not_collected do %>
                      <Parts.miss />
                    <% else %>
                      {Format.seconds_fraction(s.cpu)}
                    <% end %>
                  </td>
                  <td class="num mem">
                    <%= if s.peak_mb == :not_collected do %>
                      <Parts.miss />
                    <% else %>
                      {Format.mb(s.peak_mb)}
                    <% end %>
                  </td>
                  <td class="num">{s.alone}</td>
                  <td class="num per-catch">
                    {if s.per_catch, do: Format.minutes(s.per_catch * 60), else: "-"}
                  </td>
                </tr>
              </tbody>
            </table>
          </div>
          <p :if={@gates.steps == []} class="muted">
            {gettext(
              "No quality check ran in this period. That is normal when no work was done; if work was done, the checks may not be reporting."
            )}
          </p>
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
          <p :if={@failed == []} class="muted">
            {gettext("No quality check failed in this period. That is good.")}
          </p>
          <nav :if={@pages > 1} class="pager" data-pager>
            <.link
              :if={@page > 1}
              patch={~p"/gates?#{%{range: elem(@range, 0), page: @page - 1}}"}
              rel="prev"
            >{gettext("Newer")}</.link>
            <span class="num">{gettext("page %{page} of %{pages}", page: @page, pages: @pages)}</span>
            <.link
              :if={@page < @pages}
              patch={~p"/gates?#{%{range: elem(@range, 0), page: @page + 1}}"}
              rel="next"
            >{gettext("Older")}</.link>
          </nav>
        </div>
      <% end %>
    </Layouts.app>
    """
  end
end
