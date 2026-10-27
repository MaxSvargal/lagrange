defmodule LagrangeAdminWeb.ObservabilityLive do
  @moduledoc """
  `/observability` (`observability/FR-009`): firing and recently
  resolved alerts, every objective's 30-day budget left and its burns, and
  the health figures and the host's drift summary, read when the page opens.
  """
  @moduledoc tier: :internal
  use LagrangeAdminWeb, :live_view

  @dashboard_tabs [{"Metrics", "/dashboard/metrics"}, {"Home", "/dashboard/home"}]

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     assign(socket,
       page_title: "Observability",
       live_resource: nil,
       alerts: Lagrange.Observability.alerts(),
       objectives: Lagrange.Observability.objectives(),
       health: Lagrange.Observability.health(),
       drift: Lagrange.Observability.HostDrift.read(),
       dashboard_tabs: @dashboard_tabs
     )}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.admin
      socket={@socket}
      flash={@flash}
      fluid?={false}
      live_resource={nil}
      sidebar_open={@sidebar_open}
      preferences_manifest={@preferences_manifest}
      current_url={@current_url}
      step_up={assigns[:step_up]}
    >
      <div id="observability" class="space-y-6">
        <.page_header title="Observability" class="flex flex-wrap items-center justify-between gap-4">
          <div class="flex flex-wrap gap-2">
            <a :for={{label, href} <- @dashboard_tabs} href={href} class="btn btn-sm">{label}</a>
            <.link navigate={~p"/performance"} class="btn btn-sm">Performance</.link>
          </div>
        </.page_header>

        <.card id="alerts" title="Alerts">
          <p :if={@alerts == []} class="text-base-content/70">No alert fired in the last 7 days.</p>
          <ul :if={@alerts != []} class="divide-y divide-base-300">
            <li
              :for={alert <- @alerts}
              id={"alert-#{alert.id}"}
              data-state={alert.state}
              class="flex flex-wrap items-center justify-between gap-2 py-2"
            >
              <span class="break-all font-mono text-sm">{alert.rule}</span>
              <span class="flex items-center gap-2 text-sm">
                <span class={["badge", alert.state == :firing && "badge-error"]}>{alert.state}</span>
                <span>burn {burn(alert.burn)}</span>
                <span class="text-base-content/70">since {Calendar.strftime(
                  alert.fired_at,
                  "%Y-%m-%d %H:%M"
                )}</span>
              </span>
            </li>
          </ul>
        </.card>

        <.card id="objectives" title="Objectives">
          <p :if={@objectives == []} class="text-base-content/70">No objective is declared.</p>
          <div :if={@objectives != []} class="overflow-x-auto">
            <table class="table table-sm">
              <thead>
                <tr>
                  <th>Objective</th>
                  <th class="text-right">Budget left (30 d)</th>
                  <th class="text-right">Fast burn</th>
                  <th class="text-right">Slow burn</th>
                </tr>
              </thead>
              <tbody>
                <tr :for={objective <- @objectives} id={"objective-#{objective.name}"}>
                  <td class="break-all font-mono text-xs">{objective.name}</td>
                  <td class={["text-right", objective.budget_left < 0 && "text-error"]}>
                    {percent(objective.budget_left)}
                  </td>
                  <td class="text-right">{burn(objective.fast_burn)}</td>
                  <td class="text-right">{burn(objective.slow_burn)}</td>
                </tr>
              </tbody>
            </table>
          </div>
        </.card>

        <.card id="health" title="Health">
          <dl class="grid grid-cols-1 gap-4 sm:grid-cols-3">
            <div>
              <dt class="text-sm text-base-content/70">Stuck runs</dt>
              <dd class="text-2xl">{@health.stuck_runs}</dd>
            </div>
            <div>
              <dt class="text-sm text-base-content/70">Failed compensations (24 h)</dt>
              <dd class="text-2xl">{@health.failed_compensations}</dd>
            </div>
            <div>
              <dt class="text-sm text-base-content/70">Effect delivery lag</dt>
              <dd class="text-2xl">{seconds(@health.effect_delivery_lag_ms)}</dd>
            </div>
          </dl>
          <div :if={@drift} id="host-drift" class="mt-4">
            <p class="text-sm text-base-content/70">
              Host drift, checked {@drift.checked_at}: {@drift.changed} changed, {@drift.failed} failed
            </p>
            <ul class="mt-2 space-y-2">
              <li :for={finding <- @drift.findings} class="text-sm">
                <span class="font-mono">{finding["role"]} / {finding["task"]}</span>
                <pre :if={finding["diff"]} class="overflow-x-auto text-xs">{finding["diff"]}</pre>
              </li>
            </ul>
          </div>
        </.card>
      </div>
    </Layouts.admin>
    """
  end

  defp burn(nil), do: "–"
  defp burn(value), do: :erlang.float_to_binary(value / 1, decimals: 1)

  defp percent(share), do: "#{:erlang.float_to_binary(share * 100, decimals: 1)}%"

  defp seconds(ms), do: "#{div(ms, 1000)} s"
end
