defmodule LagrangeAdminWeb.ReplayLive do
  @moduledoc """
  `/agents/replays`: the current golden sets and every replay
  (`admin-console/FR-031`). An operator granted `configures_agents?` also
  publishes a golden set's next version and prepares a replay here; a
  prepared replay's own page (`LagrangeAdminWeb.ReplayLive.Page`) shows its
  estimate, and nothing starts until it is confirmed there.
  """
  @moduledoc tier: :internal
  use LagrangeAdminWeb, :live_view

  on_mount({LagrangeAdminWeb.AgentWriter, :guard})

  alias Lagrange.Engine
  alias Lagrange.Engine.Evals.Replays
  alias LagrangeAdminWeb.Format

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(
       page_title: "Replays",
       live_resource: nil,
       golden_form: nil,
       golden_error: nil,
       prepare_form: nil,
       prepare_error: nil
     )
     |> load()}
  end

  defp load(socket) do
    operator = socket.assigns.current_user

    assign(socket,
      golden_sets: Engine.current_golden_sets!(actor: operator),
      replays:
        Engine.list_replays!(
          actor: operator,
          query: [sort: [inserted_at: :desc]],
          load: [:experiment, :golden_set]
        ),
      experiments:
        Engine.list_experiments!(
          actor: operator,
          query: [filter: [status: [not_eq: :concluded]], sort: [key: :asc]]
        )
    )
  end

  @impl true
  def handle_event("new-golden-set", _params, socket) do
    params = %{"name" => "", "items" => "[]", "note" => ""}

    {:noreply,
     assign(socket,
       golden_form: golden_form(params, socket.assigns.current_user),
       golden_error: nil
     )}
  end

  def handle_event("publish", %{"golden_set" => params}, socket) do
    case AshPhoenix.Form.submit(socket.assigns.golden_form, params: params) do
      {:ok, set} ->
        {:noreply,
         socket
         |> assign(golden_form: nil)
         |> load()
         |> put_flash(:info, "Published #{set.name} v#{set.version}.")}

      {:error, form} ->
        {:noreply,
         assign(socket,
           golden_form: form,
           golden_error: Format.form_error(form, [:name, :items, :note, :reason])
         )}
    end
  end

  def handle_event("new-replay", _params, socket) do
    params = %{"experiment_id" => "", "golden_set_id" => "", "reason" => ""}

    {:noreply,
     assign(socket,
       prepare_form: prepare_form(params, socket.assigns.current_user),
       prepare_error: nil
     )}
  end

  def handle_event("prepare", %{"replay" => params}, socket) do
    case AshPhoenix.Form.submit(socket.assigns.prepare_form, params: params) do
      {:ok, replay} ->
        {:noreply,
         socket
         |> put_flash(
           :info,
           "Prepared: #{Replays.describe(replay.estimate)}. Nothing has started."
         )
         |> push_navigate(to: ~p"/agents/replays/#{replay.id}")}

      {:error, form} ->
        {:noreply,
         assign(socket,
           prepare_form: form,
           prepare_error: Format.form_error(form, [:experiment_id, :golden_set_id, :reason])
         )}
    end
  end

  def handle_event("cancel", _params, socket),
    do: {:noreply, assign(socket, golden_form: nil, prepare_form: nil)}

  defp golden_form(params, operator) do
    Lagrange.Engine.Evals.GoldenSet
    |> AshPhoenix.Form.for_create(:publish,
      as: "golden_set",
      actor: operator,
      params: params,
      transform_params: fn params, _type -> Map.replace_lazy(params, "items", &items/1) end
    )
    |> to_form()
  end

  defp prepare_form(params, operator) do
    Lagrange.Engine.Evals.Replay
    |> AshPhoenix.Form.for_create(:prepare, as: "replay", actor: operator, params: params)
    |> to_form()
  end

  defp items(text) do
    case Jason.decode(text || "") do
      {:ok, items} when is_list(items) -> items
      _not_a_list -> text
    end
  end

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
      <div id="replays" class="space-y-6">
        <.page_header title="Replays">
          <p :if={!@writer?} id="read-only" class="text-sm text-base-content/70">
            Read only: changing agents needs the agent-configuration permission.
          </p>
        </.page_header>

        <.card id="golden-sets">
          <div class="flex flex-wrap items-center justify-between gap-3">
            <h2 class="card-title">Golden sets</h2>
            <.button
              :if={@writer? and is_nil(@golden_form)}
              id="new-golden-set"
              phx-click="new-golden-set"
            >
              Publish a golden set
            </.button>
          </div>
          <.form
            :if={@writer? and @golden_form}
            phx-auto-recover="ignore"
            for={@golden_form}
            id="golden-form"
            phx-submit="publish"
          >
            <.input
              field={@golden_form[:name]}
              label="Name (an existing name publishes its next version)"
            />
            <.input
              field={@golden_form[:items]}
              type="textarea"
              label="Items, a JSON list: {run_id} of a house-tenant run, or {instruction, route}; an app_* item also names base: {project_id, commit}"
            />
            <.input field={@golden_form[:note]} label="Note (required)" />
            <p :if={@golden_error} id="golden-error" class="text-error">{@golden_error}</p>
            <div class="flex gap-2">
              <button type="submit" class="btn btn-primary">Publish</button>
              <button type="button" class="btn" phx-click="cancel">Cancel</button>
            </div>
          </.form>
          <p :if={@golden_sets == []} class="text-base-content/60">No golden set yet.</p>
          <.table
            :if={@golden_sets != []}
            id="golden-sets-rows"
            rows={@golden_sets}
            class="table table-sm"
            row_attrs={fn set -> %{"id" => "golden-set-#{set.id}"} end}
          >
            <:col :let={set} label="Name">{set.name}</:col>
            <:col :let={set} label="Version">v{set.version}</:col>
            <:col :let={set} label="Items" attrs={%{"data-figure" => "items"}}>
              {length(set.items)}
            </:col>
            <:col :let={set} label="Note" attrs={%{"class" => "text-sm"}}>{set.note}</:col>
          </.table>
        </.card>

        <.card id="replay-list">
          <div class="flex flex-wrap items-center justify-between gap-3">
            <h2 class="card-title">Replays</h2>
            <.button
              :if={@writer? and is_nil(@prepare_form)}
              id="new-replay"
              phx-click="new-replay"
            >
              Prepare a replay
            </.button>
          </div>
          <.form
            :if={@writer? and @prepare_form}
            phx-auto-recover="ignore"
            for={@prepare_form}
            id="prepare-form"
            phx-submit="prepare"
          >
            <div class="grid gap-x-4 sm:grid-cols-2">
              <.input
                field={@prepare_form[:experiment_id]}
                type="select"
                label="Experiment"
                prompt="Choose an experiment"
                options={Enum.map(@experiments, &{&1.key, &1.id})}
              />
              <.input
                field={@prepare_form[:golden_set_id]}
                type="select"
                label="Golden set"
                prompt="Choose a golden set"
                options={Enum.map(@golden_sets, &{"#{&1.name} v#{&1.version}", &1.id})}
              />
            </div>
            <.input field={@prepare_form[:reason]} label="Reason (required)" />
            <p :if={@prepare_error} id="prepare-error" class="text-error">{@prepare_error}</p>
            <div class="flex gap-2">
              <button type="submit" class="btn btn-primary">Prepare and show the estimate</button>
              <button type="button" class="btn" phx-click="cancel">Cancel</button>
            </div>
          </.form>
          <p :if={@replays == []} class="text-base-content/60">No replay yet.</p>
          <.table
            :if={@replays != []}
            id="replay-list-rows"
            rows={@replays}
            class="table table-sm"
            row_attrs={
              fn replay -> %{"id" => "replay-#{replay.id}", "data-status" => replay.status} end
            }
          >
            <:col :let={replay} label="Experiment">
              <.link navigate={~p"/agents/replays/#{replay.id}"} class="link">
                {replay.experiment.key}
              </.link>
            </:col>
            <:col :let={replay} label="Golden set">
              {replay.golden_set.name} v{replay.golden_set_version}
            </:col>
            <:col :let={replay} label="Status">{replay.status}</:col>
            <:col :let={replay} label="Estimate">{Replays.describe(replay.estimate)}</:col>
          </.table>
        </.card>
      </div>
    </Layouts.admin_page>
    """
  end
end
