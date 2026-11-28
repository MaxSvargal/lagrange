defmodule LagrangeAdminWeb.ExperimentLive do
  @moduledoc """
  `/agents/experiments`: every experiment with its status, routes, plans,
  allocation and arms (`admin-console/FR-030`). An operator granted
  `configures_agents?` also defines a draft here; the experiment's own page
  is `LagrangeAdminWeb.ExperimentLive.Page`.
  """
  @moduledoc tier: :internal
  use LagrangeAdminWeb, :live_view

  on_mount({LagrangeAdminWeb.AgentWriter, :guard})

  alias Lagrange.Engine.Routes
  alias LagrangeAdminWeb.Format

  @plans Lagrange.Tenancy.Plans.keys()
  @shown [:key, :allocation_percent, :min_runs_per_arm, :hypothesis, :reason]

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(
       page_title: "Experiments",
       live_resource: nil,
       form: nil,
       error: nil
     )
     |> load()}
  end

  defp load(socket) do
    experiments =
      Lagrange.Engine.list_experiments!(
        actor: socket.assigns.current_user,
        query: [sort: [inserted_at: :desc]],
        load: [:arms]
      )

    assign(socket, experiments: experiments)
  end

  @impl true
  def handle_event("new", _params, socket) do
    params = %{
      "key" => "",
      "hypothesis" => "",
      "allocation_percent" => "10",
      "min_runs_per_arm" => "30",
      "reason" => ""
    }

    {:noreply, assign(socket, form: define_form(params, socket.assigns.current_user), error: nil)}
  end

  def handle_event("define", %{"experiment" => params}, socket) do
    case AshPhoenix.Form.submit(socket.assigns.form, params: params) do
      {:ok, experiment} ->
        {:noreply,
         socket
         |> put_flash(:info, "Defined #{experiment.key} as a draft.")
         |> push_navigate(to: ~p"/agents/experiments/#{experiment.id}")}

      {:error, form} ->
        {:noreply, assign(socket, form: form, error: Format.form_error(form, @shown))}
    end
  end

  def handle_event("cancel", _params, socket), do: {:noreply, assign(socket, form: nil)}

  defp define_form(params, operator) do
    Lagrange.Engine.Evals.Experiment
    |> AshPhoenix.Form.for_create(:define,
      as: "experiment",
      actor: operator,
      params: params,
      transform_params: fn params, _type ->
        params
        |> Map.update("routes", [], &chosen/1)
        |> Map.update("plans", [], &chosen/1)
      end
    )
    |> to_form()
  end

  defp chosen(nil), do: []

  defp chosen(values), do: Enum.reject(values, &(&1 == ""))

  defp routes, do: Routes.names()
  defp plans, do: @plans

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
      <div id="experiments" class="space-y-6">
        <.page_header title="Experiments">
          <p :if={!@writer?} id="read-only" class="text-sm text-base-content/70">
            Read only: changing agents needs the agent-configuration permission.
          </p>
          <.button :if={@writer? and is_nil(@form)} id="define-new" phx-click="new">
            Define an experiment
          </.button>
        </.page_header>

        <.card :if={@writer? and @form} id="define" title="Define an experiment">
          <.form phx-auto-recover="ignore" for={@form} id="define-form" phx-submit="define">
            <div class="grid gap-x-4 sm:grid-cols-2">
              <.input field={@form[:key]} label="Key" />
              <.input field={@form[:allocation_percent]} type="number" label="Allocation, %" />
              <.input field={@form[:min_runs_per_arm]} type="number" label="Minimum runs per arm" />
            </div>
            <.input field={@form[:hypothesis]} type="textarea" label="Hypothesis" />
            <fieldset class="fieldset">
              <legend class="fieldset-legend">Routes</legend>
              <input type="hidden" name="experiment[routes][]" value="" />
              <label :for={route <- routes()} class="label">
                <input type="checkbox" name="experiment[routes][]" value={route} class="checkbox" />
                {route}
              </label>
            </fieldset>
            <fieldset class="fieldset">
              <legend class="fieldset-legend">Plans (none for every plan)</legend>
              <input type="hidden" name="experiment[plans][]" value="" />
              <label :for={plan <- plans()} class="label">
                <input type="checkbox" name="experiment[plans][]" value={plan} class="checkbox" />
                {plan}
              </label>
            </fieldset>
            <.input field={@form[:reason]} type="textarea" label="Reason (required)" />
            <p :if={@error} id="define-error" class="text-error">{@error}</p>
            <div class="flex gap-2">
              <button type="submit" class="btn btn-primary">Define</button>
              <button type="button" class="btn" phx-click="cancel">Cancel</button>
            </div>
          </.form>
        </.card>

        <.card>
          <p :if={@experiments == []} class="text-base-content/60">No experiment yet.</p>
          <.table
            :if={@experiments != []}
            id="experiment-list-rows"
            table_id="experiment-list"
            rows={@experiments}
            class="table table-sm"
            row_attrs={
              fn experiment ->
                %{"id" => "experiment-#{experiment.id}", "data-status" => experiment.status}
              end
            }
          >
            <:col :let={experiment} label="Key">
              <.link navigate={~p"/agents/experiments/#{experiment.id}"} class="link">
                {experiment.key}
              </.link>
            </:col>
            <:col :let={experiment} label="Status">{experiment.status}</:col>
            <:col :let={experiment} label="Routes">{Enum.join(experiment.routes, ", ")}</:col>
            <:col :let={experiment} label="Plans">{plan_list(experiment.plans)}</:col>
            <:col :let={experiment} label="Allocation">{experiment.allocation_percent}%</:col>
            <:col :let={experiment} label="Arms">
              {Enum.map_join(experiment.arms, ", ", &arm_label/1)}
            </:col>
          </.table>
        </.card>
      </div>
    </Layouts.admin_page>
    """
  end

  @doc false
  def plan_list([]), do: "every plan"
  def plan_list(plans), do: Enum.join(plans, ", ")

  @doc false
  def arm_label(%{control?: true} = arm), do: "#{arm.key} (control)"
  def arm_label(arm), do: arm.key
end
