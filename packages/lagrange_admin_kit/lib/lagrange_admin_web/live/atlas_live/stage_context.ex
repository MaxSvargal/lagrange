defmodule LagrangeAdminWeb.AtlasLive.StageContext do
  @moduledoc """
  `/runs/:run_id/stages/:id/context`: a recorded stage's prompt as the
  layers it was assembled from (`admin-console/FR-026`).
  """
  @moduledoc tier: :internal
  use LagrangeAdminWeb, :live_view

  alias Lagrange.Engine.Atlas.Context
  alias Lagrange.Operators.Audit
  alias LagrangeAdminWeb.Links

  @impl true
  def mount(%{"run_id" => run_id, "id" => id}, _session, socket) do
    {:ok, assign(socket, run_id: run_id, stage_id: id, page_title: "Stage context")}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    operator = socket.assigns.current_user

    case Context.view(socket.assigns.stage_id, params["call"], actor: operator) do
      {:ok, view} ->
        if connected?(socket) and not Map.get(socket.assigns, :read_recorded?, false) do
          Audit.record_read(operator, path(socket.assigns), view.tenant_id)
        end

        {:noreply, assign(socket, view: view, read_recorded?: connected?(socket))}

      {:error, _unreadable} ->
        {:noreply,
         socket
         |> put_flash(:error, "That stage cannot be read.")
         |> push_navigate(to: ~p"/runs")}
    end
  end

  defp path(assigns), do: "/runs/#{assigns.run_id}/stages/#{assigns.stage_id}/context"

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
    >
      <div id="stage-context" class="space-y-4">
        <.page_header
          title={"#{@view.stage.role} · attempt #{@view.stage.attempt} · #{@view.call}"}
          class="space-y-1"
        >
          <p class="text-sm text-base-content/70">
            <.link navigate={~p"/runs/#{@run_id}"} class="link">Run {Links.short(@run_id)}</.link>
            · prompt {@view.version}
            <span :for={call <- @view.calls} class="ml-2">
              <.link
                patch={~p"/runs/#{@run_id}/stages/#{@stage_id}/context?#{[call: call]}"}
                class="link"
              >
                {call}
              </.link>
            </span>
          </p>
        </.page_header>

        <div :if={@view.changed?} id="context-changed" role="alert" class="alert alert-warning">
          The code has changed since this stage ran: the rebuilt prompt differs from what was sent.
          The text below is the current code, not what the model saw.
        </div>
        <p
          :if={is_nil(@view.recorded_digest)}
          id="context-unrecorded"
          class="text-sm text-base-content/70"
        >
          This stage recorded no instruction digest, so the rebuilt text cannot be checked against it.
        </p>

        <p class="text-sm text-base-content/70">
          Token shares are estimates, scaled to the stage's {@view.input_tokens || "estimated"} input tokens.
        </p>

        <section
          :for={layer <- @view.layers}
          class="card bg-base-100 shadow-sm"
          data-layer={layer.name}
          data-source={layer.source}
          data-held={to_string(layer.held?)}
        >
          <details class="card-body gap-1 text-sm">
            <summary class="flex flex-wrap items-baseline gap-3 cursor-pointer">
              <span class="font-semibold">{layer.name}</span>
              <span class="badge badge-ghost badge-sm">{layer.source}</span>
              <span class="text-base-content/70" data-share>~{layer.share} tokens (estimate)</span>
              <span :if={layer.held?} class="badge badge-outline badge-sm">carried over, not resent</span>
            </summary>
            <pre class="whitespace-pre-wrap text-xs">{layer.text}</pre>
          </details>
        </section>
      </div>
    </Layouts.admin>
    """
  end
end
