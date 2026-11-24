defmodule LagrangeConsoleWeb.GatesLive do
  @moduledoc """
  Gates (`monitoring-console/FR-004`): per host and step in the chosen
  range, its runs, outcomes, cost and catches, the time saved by cache and
  skips, and the failed runs newest first, 25 to a page. The figures are
  read on the connected mount only.
  """
  use LagrangeConsoleWeb, :live_view

  alias LagrangeConsole.{Figures, GateSteps, Reads, Work}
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

  defp minutes(nil), do: "-"
  defp minutes(seconds), do: "#{round(seconds / 60)} min"

  defp secs(nil), do: "-"
  defp secs(s), do: "#{Float.round(s / 1, 1)} s"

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
      <div class="filters">
        <label>Range</label>
        <Parts.ranges path="/gates" range={elem(@range, 0)} ranges={LivePage.ranges()} />
      </div>
      <p :if={@gates == nil} class="muted" id="gates-loading">Reading the range's gate steps.</p>
      <%= if @gates do %>
        <div class="kpis">
          <div class="kpi">
            <div class="l">Step runs</div><div class="v">
              {Enum.sum(Enum.map(@gates.steps, & &1.runs))}
            </div>
          </div>
          <div class="kpi">
            <div class="l">Wall time</div><div class="v">{minutes(@gates.wall)}</div><div class="s">
              sum over all steps
            </div>
          </div>
          <div class="kpi ok">
            <div class="l">Saved</div><div class="v">{minutes(@gates.saved)}</div><div class="s">
              by cache or skip, at each step's median
            </div>
          </div>
          <div class="kpi warn">
            <div class="l">Failures caught alone</div><div class="v">{@gates.catches}</div>
          </div>
        </div>

        <div class="panel" id="steps">
          <div class="ph">
            <h2>Steps</h2><span class="sub">per host, by wall time</span>
          </div>
          <div class="tbl">
            <table class="t">
              <thead>
                <tr>
                  <th>Host</th><th>Step</th><th class="num">Runs</th><th class="num">Passed</th><th class="num">
                    Failed
                  </th><th class="num">Cached</th><th class="num">Unaffected</th><th class="num">
                    Failure share
                  </th><th class="num">From cache</th><th class="num">Slot wait p50</th><th class="num">
                    Run p50
                  </th><th class="num">p95</th><th class="num">Wall</th><th class="num">
                    Share of time
                  </th><th class="num">CPU</th><th class="num">Peak memory</th><th class="num">
                    Caught alone
                  </th><th class="num">Per catch</th>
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
                    {Figures.percent(s.fail_share)}
                  </td>
                  <td class="num">{Figures.percent(s.cache_share)}</td>
                  <td class="num wait">
                    <%= if s.wait == :not_collected do %>
                      <Parts.miss />
                    <% else %>
                      {secs(s.wait)}
                    <% end %>
                  </td>
                  <td class="num">{secs(s.p50)}</td>
                  <td class="num">{secs(s.p95)}</td>
                  <td class="num">{minutes(s.wall)}</td>
                  <td class="num share">{Figures.percent(s.share)}</td>
                  <td class="num cpu">
                    <%= if s.cpu == :not_collected do %>
                      <Parts.miss />
                    <% else %>
                      {secs(s.cpu)}
                    <% end %>
                  </td>
                  <td class="num mem">
                    <%= if s.peak_mb == :not_collected do %>
                      <Parts.miss />
                    <% else %>
                      {round(s.peak_mb)} MB
                    <% end %>
                  </td>
                  <td class="num">{s.alone}</td>
                  <td class="num per-catch">
                    {if s.per_catch, do: "#{round(s.per_catch)} min", else: "-"}
                  </td>
                </tr>
              </tbody>
            </table>
          </div>
          <p :if={@gates.steps == []} class="muted">No gate step in this range.</p>
        </div>

        <div class="panel" id="failed">
          <div class="ph">
            <h2>Failed runs</h2><span class="sub">{@failed_count} · newest first</span>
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
              <span class="num">{Parts.day(f.at)}</span>
            </li>
          </ul>
          <p :if={@failed == []} class="muted">No failed run in this range.</p>
          <nav :if={@pages > 1} class="pager" data-pager>
            <.link
              :if={@page > 1}
              patch={~p"/gates?#{%{range: elem(@range, 0), page: @page - 1}}"}
              rel="prev"
            >Newer</.link>
            <span class="num">page {@page} of {@pages}</span>
            <.link
              :if={@page < @pages}
              patch={~p"/gates?#{%{range: elem(@range, 0), page: @page + 1}}"}
              rel="next"
            >Older</.link>
          </nav>
        </div>
      <% end %>
    </Layouts.app>
    """
  end
end
