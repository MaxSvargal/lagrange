defmodule LagrangeAdminWeb.PerformanceLive do
  @moduledoc """
  `/performance`: how the agents did over a period, split by run kind,
  render, catalog item, model, route or experiment arm, and per stage
  (`admin-console/FR-033`). Split by route, each route's runs say who
  decided them, by decider (`admin-console/FR-031`). Each role's
  stage figures, split by configuration (manifest digest) on request, with
  each wall count linking to the runs that hit it in the period.

  Every figure is computed by the database when the page opens
  (`Lagrange.Engine.run_performance/4`, `role_performance/4`,
  `stage_performance/4`). A figure with nothing to compute from reads "no
  data", never 0%. The period and splits are in the URL, so a view can be
  shared.
  """
  @moduledoc tier: :internal
  use LagrangeAdminWeb, :live_view

  require Logger

  alias Lagrange.Engine.TerminalCause
  alias LagrangeAdminWeb.Format

  @periods [{"24h", "Last 24 hours", 1}, {"7d", "Last 7 days", 7}, {"30d", "Last 30 days", 30}]
  @default_period Enum.at(@periods, 1)
  @splits [
    {"", "Overall", nil},
    {"kind", "By kind", :kind},
    {"render", "By render", :render},
    {"item", "By item", :item},
    {"model", "By model", :model},
    {"route", "By route", :route},
    {"arm", "By arm", :arm}
  ]

  @stage_splits [{"", "By role", nil}, {"manifest", "By configuration", :manifest}]

  @impl true
  def mount(_params, _session, socket) do
    {:ok, assign(socket, page_title: "Performance", live_resource: nil)}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    period = Enum.find(@periods, @default_period, fn {key, _, _} -> key == params["period"] end)

    split =
      Enum.find(@splits, List.first(@splits), fn {key, _, _} -> key == (params["split"] || "") end)

    stage_split =
      Enum.find(@stage_splits, List.first(@stage_splits), fn {key, _, _} ->
        key == (params["stages"] || "")
      end)

    {_, _, days} = period
    {_, _, by} = split
    {_, _, stages_by} = stage_split
    to = DateTime.utc_now()
    from = DateTime.add(to, -days, :day)
    operator = socket.assigns.current_user

    {:noreply,
     socket
     |> assign(
       periods: @periods,
       splits: @splits,
       period: period,
       split: split,
       by: by,
       runs: :loading,
       roles: :loading,
       arms: %{},
       stage_splits: @stage_splits,
       stage_split: stage_split,
       stages_by: stages_by,
       stage_rows: :loading
     )
     |> read(:runs, fn ->
       runs = figures(Lagrange.Engine.run_performance(from, to, by, actor: operator))
       {runs, arms(by, runs, operator)}
     end)
     |> read(:roles, fn ->
       figures(Lagrange.Engine.role_performance(from, to, by, actor: operator))
     end)
     |> read(:stage_rows, fn ->
       figures(Lagrange.Engine.stage_performance(from, to, stages_by, actor: operator))
     end)}
  end

  # Each section's figures are read off the LiveView process, so a slow or
  # failed read shows in its section and the page stays up. A new period or
  # split abandons the reads still running for the old one.
  defp read(socket, key, fun) do
    socket
    |> cancel_async(key)
    |> start_async(key, fun)
  end

  @impl true
  def handle_async(:runs, {:ok, {runs, arms}}, socket),
    do: {:noreply, assign(socket, runs: runs, arms: arms)}

  def handle_async(key, {:ok, rows}, socket), do: {:noreply, assign(socket, key, rows)}

  def handle_async(key, {:exit, reason}, socket) do
    Logger.warning("performance: the #{key} figures failed: #{inspect(reason)}")

    {:noreply,
     assign(socket, key, {:error, "These figures could not be read; reload to try again."})}
  end

  # The arm groups' names, "key of experiment", read once for the page.
  defp arms(:arm, {:ok, rows}, operator) do
    ids = Enum.map(rows, & &1.arm)

    Lagrange.Engine.list_experiment_arms!(
      actor: operator,
      query: [filter: [id: [in: ids]]],
      load: [:experiment]
    )
    |> Map.new(&{&1.id, "#{&1.key} of #{&1.experiment.key}"})
  end

  defp arms(_by, _runs, _operator), do: %{}

  defp figures({:ok, rows}), do: {:ok, rows}
  defp figures({:error, error}), do: {:error, LagrangeAdminWeb.ItemAction.message(error)}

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
      <div id="performance" class="space-y-6">
        <.page_header title="Performance" class="flex flex-wrap items-center justify-between gap-4">
          <div class="flex flex-wrap gap-4">
            <div class="join">
              <.link
                :for={{key, label, _days} <- @periods}
                patch={~p"/performance?#{query(key, elem(@split, 0), elem(@stage_split, 0))}"}
                class={["btn btn-sm join-item", elem(@period, 0) == key && "btn-active"]}
              >
                {label}
              </.link>
            </div>
            <div class="join">
              <.link
                :for={{key, label, _by} <- @splits}
                patch={~p"/performance?#{query(elem(@period, 0), key, elem(@stage_split, 0))}"}
                class={["btn btn-sm join-item", elem(@split, 0) == key && "btn-active"]}
              >
                {label}
              </.link>
            </div>
          </div>
        </.page_header>

        <.card id="run-figures" title="Runs">
          <p :if={@runs == :loading} class="text-base-content/60">Loading…</p>
          <p :if={match?({:error, _}, @runs)} class="text-error">{elem(@runs, 1)}</p>
          <.table
            :if={match?({:ok, _}, @runs)}
            id="run-figures-rows"
            rows={elem(@runs, 1)}
            class="table table-sm"
            row_attrs={fn row -> %{"data-group" => @by && group_key(row, @by)} end}
          >
            <:col :let={row} :if={@by} label={group_label(@by)}>{group(row, @by, @arms)}</:col>
            <:col :let={row} label="Runs" attrs={%{"data-figure" => "runs"}}>{row.runs}</:col>
            <:col
              :let={row}
              :if={@by == :route}
              label="Decided by"
              attrs={%{"data-figure" => "deciders"}}
            >
              {deciders(row.deciders)}
            </:col>
            <:col :let={row} label="Success" attrs={%{"data-figure" => "success"}}>
              {Format.percent(row.success_rate, empty: "no data")}
            </:col>
            <:col :let={row} label="Tokens / completed">{amount(row.tokens_per_completed, 0)}</:col>
            <:col :let={row} label="Cost / completed">{amount(row.cost_per_completed, 2)}</:col>
            <:col :let={row} label="Failed turns">{row.failed_turns}</:col>
            <:col :let={row} label="Causes" attrs={%{"class" => "text-xs"}}>
              {causes(row.causes)}
            </:col>
          </.table>
        </.card>

        <.card id="role-figures" title="Stages by role">
          <p :if={@roles == :loading} class="text-base-content/60">Loading…</p>
          <p :if={match?({:error, _}, @roles)} class="text-error">{elem(@roles, 1)}</p>
          <.table
            :if={match?({:ok, _}, @roles)}
            id="role-figures-rows"
            rows={elem(@roles, 1)}
            class="table table-sm"
            row_attrs={fn row -> %{"id" => !@by && "role-#{row.role}", "data-role" => row.role} end}
          >
            <:col :let={row} :if={@by} label={group_label(@by)}>{group(row, @by, @arms)}</:col>
            <:col :let={row} label="Role">{row.role}</:col>
            <:col :let={row} label="Stages">{row.stages}</:col>
            <:col :let={row} label="p50">{Format.duration(row.p50_ms, empty: "no data")}</:col>
            <:col :let={row} label="p95">{Format.duration(row.p95_ms, empty: "no data")}</:col>
            <:col :let={row} label="Retry rate" attrs={%{"data-figure" => "retry"}}>
              {Format.percent(row.retry_rate, empty: "no data")}
            </:col>
          </.table>
        </.card>

        <.card id="stage-figures">
          <div class="flex flex-wrap items-center justify-between gap-4">
            <h2 class="card-title">Stage figures</h2>
            <div class="join">
              <.link
                :for={{key, label, _by} <- @stage_splits}
                patch={~p"/performance?#{query(elem(@period, 0), elem(@split, 0), key)}"}
                class={["btn btn-sm join-item", elem(@stage_split, 0) == key && "btn-active"]}
                data-stage-split={key}
              >
                {label}
              </.link>
            </div>
          </div>
          <p :if={@stage_rows == :loading} class="text-base-content/60">Loading…</p>
          <p :if={match?({:error, _}, @stage_rows)} class="text-error">{elem(@stage_rows, 1)}</p>
          <div :if={match?({:ok, _}, @stage_rows)} class="overflow-x-auto">
            <.table
              id="stage-figures-rows"
              rows={elem(@stage_rows, 1)}
              class="table table-sm"
              row_attrs={
                fn row -> %{"data-role" => row.role, "data-digest" => row[:manifest_digest]} end
              }
            >
              <:col :let={row} label="Role">{row.role}</:col>
              <:col
                :let={row}
                :if={@stages_by}
                label="Configuration"
                attrs={%{"class" => "font-mono"}}
              >
                {configuration(row.manifest_digest)}
              </:col>
              <:col :let={row} label="Stages" attrs={%{"data-figure" => "stages"}}>{row.stages}</:col>
              <:col :let={row} label="p50 time">{Format.duration(row.p50_ms, empty: "no data")}</:col>
              <:col :let={row} label="p50 tokens in / out" attrs={%{"data-figure" => "tokens"}}>
                {pair(row.p50_input_tokens, row.p50_output_tokens)}
              </:col>
              <:col :let={row} label="p50 cost">{median(row.p50_cost_usd)}</:col>
              <:col :let={row} label="p50 turns">{median(row.p50_turns)}</:col>
              <:col :let={row} label="p50 tool calls" attrs={%{"data-figure" => "tool-calls"}}>
                {median(row.p50_tool_calls)}
              </:col>
              <:col :let={row} label="Wall rate" attrs={%{"data-figure" => "wall-rate"}}>
                {Format.percent(row.wall_rate, empty: "no data")}
              </:col>
              <:col :let={row} label="Walls" attrs={%{"class" => "text-xs"}}>
                <span :if={row.walls == %{}}>—</span>
                <.link
                  :for={{code, count} <- Enum.sort(row.walls)}
                  navigate={~p"/runs?#{wall_runs(code, row, elem(@period, 0))}"}
                  class="link mr-2"
                  data-wall={code}
                >
                  {code}: {count}
                </.link>
              </:col>
              <:col :let={row} label="Tools most called" attrs={%{"class" => "text-xs"}}>
                {tools(row.tools)}
              </:col>
            </.table>
          </div>
        </.card>
      </div>
    </Layouts.admin>
    """
  end

  defp query(period, split, stages) do
    %{period: period}
    |> then(&if(split == "", do: &1, else: Map.put(&1, :split, split)))
    |> then(&if(stages == "", do: &1, else: Map.put(&1, :stages, stages)))
  end

  defp group_label(:kind), do: "Kind"
  defp group_label(:render), do: "Render"
  defp group_label(:item), do: "Item"
  defp group_label(:model), do: "Model"
  defp group_label(:route), do: "Route"
  defp group_label(:arm), do: "Arm"

  defp group_key(row, by), do: to_string(Map.get(row, by) || "none")

  defp group(row, :arm, arms), do: Map.get(arms, row.arm, row.arm)
  defp group(row, by, _arms), do: Map.get(row, by) || "none"

  defp deciders(deciders) do
    case Enum.reject(deciders, fn {_decider, count} -> count == 0 end) do
      [] -> "—"
      counts -> counts |> Enum.sort() |> Enum.map_join(", ", fn {by, n} -> "#{by} #{n}" end)
    end
  end

  @no_data "no data"

  defp amount(nil, _places), do: @no_data

  defp amount(%Decimal{} = value, places),
    do: value |> Decimal.round(places) |> Decimal.to_string(:normal)

  defp causes(causes) when causes == %{}, do: "—"

  defp causes(causes) do
    causes
    |> Enum.sort_by(fn {_cause, count} -> -count end)
    |> Enum.map_join(", ", fn {cause, count} -> "#{TerminalCause.label(cause)}: #{count}" end)
  end

  # The runs behind a wall count: that role's stages in this period that hit
  # the wall, under this configuration when the figures are split by one.
  defp wall_runs(code, row, period) do
    %{wall: code, role: row.role, period: period}
    |> then(&if(row[:manifest_digest], do: Map.put(&1, :digest, row.manifest_digest), else: &1))
  end

  defp configuration(nil), do: "no configuration"
  defp configuration(digest), do: String.slice(digest, 0, 12)

  defp median(nil), do: @no_data

  defp median(value) when is_float(value) do
    rounded = Float.round(value, 1)

    if rounded == trunc(rounded),
      do: Integer.to_string(trunc(rounded)),
      else: Float.to_string(rounded)
  end

  defp median(value), do: to_string(value)

  defp pair(a, b), do: "#{median(a)} / #{median(b)}"

  defp tools([]), do: "—"
  defp tools(tools), do: Enum.map_join(tools, ", ", &"#{&1.name} × #{&1.calls}")
end
