defmodule LagrangeAdminWeb.WebExperimentLive do
  @moduledoc """
  `/experiments/web`: every declared product experiment and flag with its
  version, weights, control and conclusion, and for a chosen experiment and
  period each variant's enrolments, goal rates, lift and p-value against the
  control, and the sample ratio warning (`admin-console/FR-064`).
  """
  @moduledoc tier: :internal
  use LagrangeAdminWeb, :live_view

  alias LagrangeAdminWeb.WebExperimentLive.Stats
  alias LagrangeWeb.Experiments.Config

  @enrolled "lagrange.experiment.enrolled.count"
  @goal "lagrange.experiment.goal.count"
  @periods [{"24 hours", 1}, {"7 days", 7}, {"30 days", 30}, {"90 days", 90}]
  @ratio_alarm 0.001

  @impl true
  def mount(_params, _session, socket) do
    declarations =
      Enum.map(Config.declarations(), &Map.put(&1, :conclusion, Config.conclusion(&1)))

    {:ok,
     assign(socket,
       page_title: "Web experiments",
       live_resource: nil,
       declarations: declarations,
       periods: @periods
     )}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    declarations = socket.assigns.declarations
    chosen = Enum.find(declarations, &(Atom.to_string(&1.key) == params["key"]))
    chosen = chosen || List.first(declarations)
    days = Enum.find_value(@periods, 30, fn {_, d} -> "#{d}" == params["days"] && d end)

    {:noreply, assign(socket, chosen: chosen, days: days, result: chosen && result(chosen, days))}
  end

  defp result(declaration, days) do
    now = DateTime.utc_now()
    range = {DateTime.add(now, -days, :day), DateTime.add(now, 60)}
    key = Atom.to_string(declaration.key)

    enrolled =
      for %{tags: %{"experiment" => ^key, "variant" => v}, count: c} <-
            Lagrange.Observability.totals(@enrolled, range),
          into: %{},
          do: {v, c}

    goals =
      for %{tags: %{"experiment" => ^key, "variant" => v, "goal" => g}, count: c} <-
            Lagrange.Observability.totals(@goal, range),
          into: %{},
          do: {{v, g}, c}

    goal_names = Enum.map(declaration.goals, &Atom.to_string/1)
    control = Atom.to_string(declaration.control)

    rows =
      for {name, weight} <- declaration.variants,
          name = Atom.to_string(name),
          do: row(name, weight, control, goal_names, enrolled, goals)

    ratio = Stats.sample_ratio(Enum.map(rows, & &1.enrolled), Enum.map(rows, & &1.weight))

    %{
      rows: rows,
      goals: goal_names,
      ratio: ratio,
      mismatch?: ratio != nil and ratio < @ratio_alarm
    }
  end

  defp row(name, weight, control, goal_names, enrolled, goals) do
    n = Map.get(enrolled, name, 0)
    control_n = Map.get(enrolled, control, 0)

    figures =
      for goal <- goal_names do
        x = Map.get(goals, {name, goal}, 0)
        control_x = Map.get(goals, {control, goal}, 0)

        %{
          goal: goal,
          count: x,
          rate: n > 0 && x / n,
          interval: Stats.wilson(x, n),
          lift: name != control && lift(x, n, control_x, control_n),
          p: name != control && Stats.two_proportion(control_x, control_n, x, n)
        }
      end

    %{name: name, weight: weight, control?: name == control, enrolled: n, goals: figures}
  end

  defp lift(_x, n, control_x, control_n) when n == 0 or control_n == 0 or control_x == 0, do: nil
  defp lift(x, n, control_x, control_n), do: x / n / (control_x / control_n) - 1

  @impl true
  def handle_event("period", %{"key" => key, "days" => days}, socket),
    do: {:noreply, push_patch(socket, to: ~p"/experiments/web?#{[key: key, days: days]}")}

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.admin_page
      socket={@socket}
      flash={@flash}
      sidebar_open={@sidebar_open}
      preferences_manifest={@preferences_manifest}
      current_url={@current_url}
      step_up={assigns[:step_up]}
    >
      <div id="web-experiments" class="space-y-6">
        <.page_header title="Web experiments" />

        <.card id="declarations" title="Declared experiments and flags">
          <p :if={@declarations == []} class="text-base-content/70">
            The product declares no experiment or flag.
          </p>
          <div :if={@declarations != []} class="overflow-x-auto">
            <table class="table table-sm">
              <thead>
                <tr>
                  <th>Key</th>
                  <th>Version</th>
                  <th>Weights</th>
                  <th>Control</th>
                  <th>Deployment</th>
                </tr>
              </thead>
              <tbody>
                <tr
                  :for={declaration <- @declarations}
                  id={"declaration-#{declaration.key}"}
                  data-concluded={declaration.conclusion}
                >
                  <td>
                    <.link
                      patch={~p"/experiments/web?#{[key: declaration.key, days: @days]}"}
                      class="link"
                    >
                      {declaration.key}
                    </.link>
                  </td>
                  <td>{declaration.version}</td>
                  <td>{weights(declaration.variants)}</td>
                  <td>{declaration.control}</td>
                  <td>
                    <span :if={declaration.conclusion} class="badge badge-info">
                      concluded at {declaration.conclusion}
                    </span>
                    <span :if={!declaration.conclusion}>running</span>
                  </td>
                </tr>
              </tbody>
            </table>
          </div>
        </.card>

        <.card :if={@chosen} id="result" title={"Result of #{@chosen.key}"}>
          <form id="period" phx-change="period" class="mb-4">
            <input type="hidden" name="key" value={@chosen.key} />
            <select name="days" class="select select-sm" aria-label="Period">
              <option :for={{label, days} <- @periods} value={days} selected={days == @days}>
                {label}
              </option>
            </select>
          </form>

          <p :if={@result.mismatch?} id="ratio-warning" role="alert" class="alert alert-warning mb-4">
            Sample ratio mismatch: enrolments do not follow the weights (p {p(@result.ratio)}).
            Find the cause before reading the result.
          </p>

          <div class="overflow-x-auto">
            <table class="table table-sm">
              <thead>
                <tr>
                  <th>Variant</th>
                  <th class="text-right">Enrolled</th>
                  <th :for={goal <- @result.goals}>{goal}</th>
                </tr>
              </thead>
              <tbody>
                <tr :for={row <- @result.rows} id={"variant-#{row.name}"}>
                  <td>{row.name}{if row.control?, do: " (control)"}</td>
                  <td class="text-right">{row.enrolled}</td>
                  <td :for={figure <- row.goals} id={"variant-#{row.name}-#{figure.goal}"}>
                    <div>{figure.count} · {rate(figure.rate, figure.interval)}</div>
                    <div :if={!row.control?} class="text-sm text-base-content/70">
                      lift {lift(figure.lift)} · p {p(figure.p)}
                    </div>
                  </td>
                </tr>
              </tbody>
            </table>
          </div>

          <p id="fixed-horizon" class="mt-4 text-sm text-base-content/70">
            These are fixed-horizon tests: choose the sample size before the start and read the
            p-value once it is reached. Checking repeatedly and stopping at the first p below 0.05
            finds differences that are not there.
          </p>
        </.card>
      </div>
    </Layouts.admin_page>
    """
  end

  defp weights(variants), do: Enum.map_join(variants, ", ", fn {name, w} -> "#{name} #{w}" end)

  defp rate(false, _interval), do: "no enrolment"

  defp rate(rate, {low, high}),
    do: "#{percent(rate, 2)} (#{percent(low, 2)}–#{percent(high, 2)})"

  defp lift(value) when is_float(value),
    do: "#{if value >= 0, do: "+"}#{percent(value, 1)}"

  defp lift(_value), do: "n/a"

  defp p(value) when is_float(value), do: :erlang.float_to_binary(value, decimals: 4)
  defp p(_value), do: "n/a"

  defp percent(value, decimals),
    do: "#{:erlang.float_to_binary(value * 100, decimals: decimals)}%"
end
