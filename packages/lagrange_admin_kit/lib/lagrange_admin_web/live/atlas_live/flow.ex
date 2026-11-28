defmodule LagrangeAdminWeb.AtlasLive.Flow do
  @moduledoc """
  `/agents/flow`: one row per handoff key with its producer, the carriers
  that take it forward and its readers (`admin-console/FR-025`).
  """
  @moduledoc tier: :internal
  use LagrangeAdminWeb, :live_view

  alias LagrangeAdminWeb.AtlasLive.Shared

  @impl true
  def mount(_params, _session, socket), do: {:ok, assign(socket, page_title: "Data flow")}

  @impl true
  def handle_params(params, _uri, socket) do
    plan = Shared.plan(params)
    pipeline = Shared.pipeline(params)

    {:noreply,
     socket
     |> assign(plan: plan, pipeline: pipeline)
     |> Shared.assign_view(fn ->
       {_context, atlas} = Shared.load(plan, pipeline)
       atlas
     end)}
  end

  @impl true
  def handle_event("plan", %{"plan" => _plan} = params, socket) do
    query = [plan: Shared.plan(params)] ++ Shared.pipeline_query(Shared.pipeline(params))
    {:noreply, push_patch(socket, to: ~p"/agents/flow?#{query}")}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.admin_page
      socket={@socket}
      flash={@flash}
      fluid?={true}
      sidebar_open={@sidebar_open}
      preferences_manifest={@preferences_manifest}
      current_url={@current_url}
      step_up={assigns[:step_up]}
    >
      <div id="atlas-flow" class="space-y-4">
        <Shared.header current={:flow} plan={@plan} pipeline={@pipeline} title="Data flow" />
        <p class="text-sm text-base-content/70">
          What moves between agents: each stage's output keys, then the keys every stage input carries.
        </p>
        <Shared.view_result :let={atlas} result={@view}>
          <div class="overflow-x-auto">
            <.table
              id="flow-rows"
              table_id="flow"
              rows={atlas.flow}
              class="table table-sm"
              row_attrs={
                fn row ->
                  %{"data-subject" => row.subject, "data-unconsumed" => to_string(row.unconsumed)}
                end
              }
            >
              <:col :let={row} label="Key"><code>{row.subject}</code></:col>
              <:col :let={row} label="Producer">{row.producer}</:col>
              <:col :let={row} label="Carried by">{Enum.join(row.carriers, ", ")}</:col>
              <:col :let={row} label="Read by">
                <span :if={row.unconsumed} class="badge badge-warning badge-sm">unconsumed</span>
                <.link
                  :for={reader <- row.readers}
                  navigate={~p"/agents/map/#{reader}?#{[plan: @plan]}"}
                  class="link mr-2"
                >
                  {reader}
                </.link>
                <span :if={row.engine} class="text-base-content/70">platform: {row.engine}</span>
              </:col>
            </.table>
          </div>
        </Shared.view_result>
      </div>
    </Layouts.admin_page>
    """
  end
end
