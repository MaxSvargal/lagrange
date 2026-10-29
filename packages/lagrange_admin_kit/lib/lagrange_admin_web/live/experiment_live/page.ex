defmodule LagrangeAdminWeb.ExperimentLive.Page do
  @moduledoc """
  `/agents/experiments/:id`: one experiment (`admin-console/FR-030`). Every
  operator sees its arms with their figures, each guardrail's reading against
  control and, once stopped, why. A figure of an arm below the minimum runs
  reads "too few runs to compare", never as a difference.

  An operator granted `configures_agents?` also sees the controls: add an arm
  while the experiment is a draft, then start, pause,
  resume, stop and conclude it. Each act takes a reason and goes through
  `Lagrange.Engine` as the operator, so the resource's policy refuses a crafted
  request from anyone else and the audit log records it.
  """
  @moduledoc tier: :internal
  use LagrangeAdminWeb, :live_view

  require Logger

  on_mount({LagrangeAdminWeb.AgentWriter, :guard})

  alias Lagrange.Engine
  alias Lagrange.Engine.Evals.Experiments
  alias Lagrange.Engine.Evals.Experiments.Results
  alias LagrangeAdminWeb.ExperimentLive
  alias LagrangeAdminWeb.Format

  @too_few "too few runs to compare"
  @acts %{
    "start" => {"Start", [:draft]},
    "pause" => {"Pause", [:running]},
    "resume" => {"Resume", [:paused]},
    "stop" => {"Stop", [:running, :paused]},
    "conclude" => {"Conclude", [:stopped]}
  }
  @act_order ~w(start pause resume stop conclude)
  @settle_ms 1_500

  @impl true
  def mount(%{"id" => id}, _session, socket) do
    operator = socket.assigns.current_user

    case Engine.get_experiment(id, actor: operator) do
      {:ok, experiment} ->
        if connected?(socket),
          do: Phoenix.PubSub.subscribe(Lagrange.Platform.Config.pubsub(), Experiments.topic())

        {:ok,
         socket
         |> assign(
           page_title: "Experiment #{experiment.key}",
           live_resource: nil,
           dialog: nil,
           experiment: experiment,
           results: nil,
           results_error: false,
           reading?: false,
           stale?: false,
           settling: nil
         )
         |> read_results()}

      {:error, _not_found} ->
        {:ok,
         socket
         |> put_flash(:error, "That experiment does not exist.")
         |> push_navigate(to: ~p"/agents/experiments")}
    end
  end

  defp read_results(%{assigns: %{reading?: true}} = socket), do: assign(socket, stale?: true)

  defp read_results(socket) do
    if connected?(socket) do
      experiment = socket.assigns.experiment

      socket
      |> assign(reading?: true, stale?: false)
      |> start_async(:results, fn -> Results.for_experiment(experiment) end)
    else
      socket
    end
  end

  defp reload(socket) do
    experiment =
      Engine.get_experiment!(socket.assigns.experiment.id, actor: socket.assigns.current_user)

    socket |> assign(experiment: experiment) |> read_results()
  end

  @impl true
  def handle_async(:results, {:ok, results}, socket) do
    socket = assign(socket, results: results, results_error: false, reading?: false)
    {:noreply, if(socket.assigns.stale?, do: read_results(socket), else: socket)}
  end

  def handle_async(:results, {:exit, reason}, socket) do
    Logger.warning("experiment results read failed: #{inspect(reason)}")
    {:noreply, assign(socket, results_error: true, reading?: false, stale?: false)}
  end

  @impl true
  def handle_info(
        {:experiment, _event, %{id: id}},
        %{assigns: %{experiment: %{id: id}, settling: nil}} = socket
      ),
      do: {:noreply, assign(socket, settling: Process.send_after(self(), :settled, @settle_ms))}

  def handle_info(:settled, socket),
    do: {:noreply, socket |> assign(settling: nil) |> reload()}

  def handle_info(_message, socket), do: {:noreply, socket}

  @impl true
  def handle_event("act", %{"act" => act}, socket) when is_map_key(@acts, act),
    do: {:noreply, assign(socket, dialog: %{kind: :act, act: act, error: nil})}

  def handle_event("new-arm", _params, socket),
    do: {:noreply, assign(socket, dialog: %{kind: :arm, error: nil})}

  def handle_event("confirm", params, %{assigns: %{dialog: %{} = dialog}} = socket) do
    case confirm(dialog, params, socket.assigns) do
      {:ok, message} ->
        {:noreply, socket |> assign(dialog: nil) |> reload() |> put_flash(:info, message)}

      {:error, error} ->
        {:noreply, assign(socket, dialog: %{dialog | error: Format.error(error)})}
    end
  end

  def handle_event("cancel", _params, socket), do: {:noreply, assign(socket, dialog: nil)}

  defp confirm(%{kind: :act, act: act}, %{"reason" => reason}, %{
         experiment: experiment,
         current_user: operator
       }) do
    with {:ok, experiment} <- act(act, experiment, %{reason: reason}, actor: operator),
         do: {:ok, "#{act_label(act)}: #{experiment.key} is #{experiment.status}."}
  end

  defp confirm(%{kind: :arm}, params, %{experiment: experiment, current_user: operator}) do
    attrs = %{
      experiment_id: experiment.id,
      key: params["key"],
      control?: params["control"] == "true",
      weight: params["weight"],
      reason: params["reason"]
    }

    with {:ok, arm} <- Engine.add_experiment_arm(attrs, actor: operator),
         do: {:ok, "Added the arm #{arm.key}."}
  end

  defp act("start", experiment, args, opts), do: Engine.start_experiment(experiment, args, opts)
  defp act("pause", experiment, args, opts), do: Engine.pause_experiment(experiment, args, opts)
  defp act("resume", experiment, args, opts), do: Engine.resume_experiment(experiment, args, opts)
  defp act("stop", experiment, args, opts), do: Engine.stop_experiment(experiment, args, opts)

  defp act("conclude", experiment, args, opts),
    do: Engine.conclude_experiment(experiment, args, opts)

  defp acts(status), do: Enum.filter(@act_order, &(status in elem(@acts[&1], 1)))
  defp act_label(act), do: elem(@acts[act], 0)

  @impl true
  def render(assigns) do
    assigns = assign(assigns, too_few: @too_few)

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
      <div id="experiment" class="space-y-6">
        <.link navigate={~p"/agents/experiments"} class="link link-hover text-sm text-base-content/70">
          <.icon name="hero-arrow-left" class="size-4" /> Experiments
        </.link>

        <.page_header title={"Experiment #{@experiment.key}"} class="space-y-1">
          <div class="flex flex-wrap items-center gap-2 text-sm text-base-content/70">
            <span id="experiment-status" class="badge">{@experiment.status}</span>
            <span>Routes: {Enum.join(@experiment.routes, ", ")}</span>
            <span>Plans: {ExperimentLive.plan_list(@experiment.plans)}</span>
            <span>Allocation: {@experiment.allocation_percent}%</span>
            <span>Minimum runs per arm: {@experiment.min_runs_per_arm}</span>
          </div>
          <p class="text-sm">{@experiment.hypothesis}</p>
          <p :if={!@writer?} id="read-only" class="text-sm text-base-content/70">
            Read only: changing agents needs the agent-configuration permission.
          </p>
        </.page_header>

        <section
          :if={@experiment.stopped_by || @experiment.stop_code}
          id="stop-reason"
          class="alert alert-warning"
        >
          {stop_words(@experiment)}
        </section>

        <div :if={@writer?} id="controls" class="flex flex-wrap gap-2">
          <.button
            :for={act <- acts(@experiment.status)}
            phx-click="act"
            phx-value-act={act}
            data-act={act}
          >
            {act_label(act)}
          </.button>
          <.button :if={@experiment.status == :draft} phx-click="new-arm" data-act="new-arm">
            Add an arm
          </.button>
        </div>

        <.card :if={@writer? and @dialog} id="dialog">
          <h2 class="card-title">{dialog_title(@dialog)}</h2>
          <form phx-auto-recover="ignore" id="confirm-form" phx-submit="confirm">
            <div :if={@dialog.kind == :arm} class="grid gap-x-4 sm:grid-cols-3">
              <.input name="key" value="" label="Key" />
              <.input name="weight" value="1" type="number" label="Weight" />
              <.input name="control" value={false} type="checkbox" label="Control" />
            </div>
            <.input name="reason" value="" type="textarea" label="Reason (required)" />
            <p :if={@dialog.error} id="dialog-error" class="text-error">{@dialog.error}</p>
            <div class="flex gap-2">
              <button type="submit" class="btn btn-primary">Confirm</button>
              <button type="button" class="btn" phx-click="cancel">Cancel</button>
            </div>
          </form>
        </.card>

        <div :if={@results_error} id="results-error" role="alert" class="alert alert-warning">
          The figures could not be read. Reload the page to try again.
        </div>
        <p :if={is_nil(@results) and not @results_error} id="results-loading" class="text-sm">
          Reading the figures…
        </p>

        <.card :if={@results} id="arms" title="Arms">
          <p :if={@results.arms == []} class="text-base-content/60">No arm yet.</p>
          <div :if={@results.arms != []} class="overflow-x-auto">
            <.table
              id="arms-rows"
              rows={@results.arms}
              class="table table-sm"
              row_attrs={fn row -> %{"data-arm" => row.arm.key} end}
            >
              <:col :let={row} label="Arm">{ExperimentLive.arm_label(row.arm)}</:col>
              <:col :let={row} label="Projects" attrs={%{"data-figure" => "projects"}}>
                {row.projects}
              </:col>
              <:col :let={row} label="Runs" attrs={%{"data-figure" => "runs"}}>{row.runs}</:col>
              <:col :let={row} label="Verifier pass rate" attrs={%{"data-figure" => "pass-rate"}}>
                {figure(row, Format.percent(row.verifier_pass_rate, empty: "no data"))}
              </:col>
              <:col :let={row} label="Median time">
                {figure(row, Format.duration(row.p50_ms, empty: "no data"))}
              </:col>
              <:col :let={row} label="p95 time">
                {figure(row, Format.duration(row.p95_ms, empty: "no data"))}
              </:col>
              <:col :let={row} label="Median cost">
                {figure(row, Format.usd(row.median_cost, empty: "no data"))}
              </:col>
              <:col :let={row} label="Wall rate" attrs={%{"data-figure" => "wall-rate"}}>
                {figure(row, Format.percent(row.wall_rate, empty: "no data"))}
              </:col>
              <:col :let={row} label="Top walls" attrs={%{"class" => "text-xs"}}>
                {walls(row.top_walls)}
              </:col>
            </.table>
          </div>
        </.card>

        <.card :if={@results} id="guardrails" title="Guardrails">
          <p :if={@results.guardrails == []} class="text-base-content/60">
            A guardrail needs a control arm and a treatment arm.
          </p>
          <.table
            :if={@results.guardrails != []}
            id="guardrails-rows"
            rows={@results.guardrails}
            class="table table-sm"
            row_attrs={
              fn reading -> %{"data-guardrail" => reading.code, "data-arm" => reading.arm.key} end
            }
          >
            <:col :let={reading} label="Guardrail">{guardrail_name(reading.code)}</:col>
            <:col :let={reading} label="Arm">{reading.arm.key}</:col>
            <:col :let={reading} label="Control" attrs={%{"data-figure" => "control"}}>
              {value(reading.code, reading.control_summary.mean)}
            </:col>
            <:col :let={reading} label="Treatment" attrs={%{"data-figure" => "treatment"}}>
              {value(reading.code, reading.treatment.mean)}
            </:col>
            <:col :let={reading} label="Threshold" attrs={%{"data-figure" => "threshold"}}>
              {threshold(reading.code, reading.threshold)}
            </:col>
            <:col :let={reading} label="Bound" attrs={%{"data-figure" => "bound"}}>
              {bound(@results.enough? and reading.valid?, reading, @too_few)}
            </:col>
          </.table>
        </.card>
      </div>
    </Layouts.admin>
    """
  end

  defp dialog_title(%{kind: :act, act: act}), do: "#{act_label(act)} the experiment"
  defp dialog_title(%{kind: :arm}), do: "Add an arm"

  defp stop_words(%{status: :paused, stop_code: :sample_ratio, stop_facts: facts}),
    do:
      "Paused by the guardrail: the assignments split #{inspect(facts["assignments"])} " <>
        "against the weights #{inspect(facts["weights"])}."

  defp stop_words(%{stopped_by: :guardrail, stop_code: code, stop_facts: facts}),
    do:
      "Stopped by the guardrail: #{guardrail_name(code)} of #{facts["arm"]} was " <>
        "#{value(code, facts["treatment_value"])} against control's " <>
        "#{value(code, facts["control_value"])}, past #{threshold(code, facts["threshold"])} " <>
        "(lower bound #{facts["lower_bound"]})."

  defp stop_words(%{stopped_by: :operator}), do: "Stopped by an operator."
  defp stop_words(%{stop_code: code}), do: "Paused: #{code}."

  defp guardrail_name(code) when code in [:wall_rate, "wall_rate"], do: "Wall rate"
  defp guardrail_name(code) when code in [:failure_rate, "failure_rate"], do: "Failure rate"
  defp guardrail_name(code) when code in [:cost_ratio, "cost_ratio"], do: "Median cost"
  defp guardrail_name(code), do: to_string(code)

  defp value(code, mean) when code in [:cost_ratio, "cost_ratio"],
    do: Format.usd(mean, empty: "no data")

  defp value(_rate, mean), do: Format.percent(mean, empty: "no data")

  defp threshold(code, ratio) when code in [:cost_ratio, "cost_ratio"],
    do: "at most #{ratio}× control"

  defp threshold(_rate, points), do: "+#{Float.round(points * 100.0, 1)} points"

  defp bound(false, _reading, too_few), do: too_few

  defp bound(true, %{code: :cost_ratio} = reading, _too_few),
    do: "treatment − #{reading.threshold}× control ≥ #{Float.round(reading.lower, 4)}"

  defp bound(true, reading, _too_few),
    do: "difference ≥ #{Float.round(reading.lower * 100, 1)} points"

  defp figure(%{enough?: false}, text), do: "#{text} (#{@too_few})"
  defp figure(_row, text), do: text

  defp walls([]), do: "—"
  defp walls(walls), do: Enum.map_join(walls, ", ", fn {code, count} -> "#{code}: #{count}" end)
end
