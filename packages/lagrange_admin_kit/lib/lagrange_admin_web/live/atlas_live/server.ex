defmodule LagrangeAdminWeb.AtlasLive.Server do
  @moduledoc """
  `/agents/live`: queues, harness processes, stage leases, sandboxes and
  the last day's invariant walls, polled every 5 s (`admin-console/FR-027`).
  """
  @moduledoc tier: :internal
  use LagrangeAdminWeb, :live_view

  require Logger

  alias Lagrange.Engine.Atlas.Live
  alias LagrangeAdminWeb.AtlasLive.Feed
  alias LagrangeAdminWeb.AtlasLive.Shared

  @poll_ms 5_000

  @impl true
  def mount(params, _session, socket) do
    socket =
      assign(socket, page_title: "Live work", plan: Shared.plan(params), live: nil, error: nil)

    if connected?(socket) do
      Phoenix.PubSub.subscribe(Lagrange.Platform.Config.pubsub(), Feed.topic())
      {:ok, refresh(socket)}
    else
      {:ok, socket}
    end
  end

  @impl true
  def handle_info(:poll, socket), do: {:noreply, refresh(socket)}

  def handle_info({Feed, snapshot}, socket),
    do: {:noreply, assign(socket, live: snapshot, error: nil)}

  @impl true
  def handle_async(:live, {:ok, snapshot}, socket) do
    Feed.publish(snapshot)
    {:noreply, socket |> assign(live: snapshot, error: nil) |> poll()}
  end

  def handle_async(:live, {:exit, reason}, socket) do
    Feed.release()
    Logger.warning("/agents/live could not read the live work: #{Exception.format_exit(reason)}")
    {:noreply, socket |> assign(error: true) |> poll()}
  end

  defp refresh(socket) do
    case Feed.checkout() do
      {:fresh, snapshot} ->
        socket |> assign(live: snapshot, error: nil) |> poll()

      {:wait, last} ->
        socket |> assign(live: socket.assigns.live || last) |> poll()

      {:read, last} ->
        socket
        |> assign(live: socket.assigns.live || last)
        |> start_async(:live, &Live.snapshot/0)
    end
  end

  defp poll(socket) do
    Process.send_after(self(), :poll, @poll_ms)
    socket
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
      <div id="atlas-live" class="space-y-6">
        <Shared.header current={:live} plan={@plan} title="Live work" />
        <div :if={@error} id="live-error" role="alert" class="alert alert-warning text-sm">
          The live work could not be read; retrying every 5 seconds.
        </div>
        <p :if={!@live} id="live-loading" class="text-sm text-base-content/70">
          Reading this node's live work…
        </p>
        <p :if={@live} class="text-sm text-base-content/70">
          This node, as of {Calendar.strftime(@live.at, "%H:%M:%S")} UTC, refreshed every 5 seconds.
        </p>

        <div :if={@live} class="space-y-6">
          <section class="space-y-2">
            <h2 class="text-lg font-semibold">Queues</h2>
            <.table
              id="live-queues-rows"
              table_id="live-queues"
              rows={@live.queues}
              class="table table-sm"
              row_attrs={
                fn queue -> %{"data-queue" => queue.name, "data-late" => to_string(queue.late?)} end
              }
            >
              <:col :let={queue} label="Queue"><code>{queue.name}</code></:col>
              <:col :let={queue} label="Available">{queue.available}</:col>
              <:col :let={queue} label="Executing">{queue.executing}</:col>
              <:col :let={queue} label="Scheduled">{queue.scheduled}</:col>
              <:col :let={queue} label="Oldest available" attrs={%{"data-age" => true}}>
                {age(queue.oldest_age)}
                <span :if={queue.late?} class="badge badge-warning badge-sm">late</span>
              </:col>
            </.table>
          </section>

          <section class="space-y-2">
            <h2 class="text-lg font-semibold">Processes</h2>
            <p :if={@live.processes == []} class="text-sm">No harness process is running.</p>
            <.table
              :if={@live.processes != []}
              id="live-processes-rows"
              table_id="live-processes"
              rows={@live.processes}
              class="table table-sm"
              row_attrs={
                fn process ->
                  %{"data-process" => process.kind, "data-orphan" => to_string(process.orphan?)}
                end
              }
            >
              <:col :let={process} label="Kind">{kind(process.kind)}</:col>
              <:col :let={process} label="Of">
                <.link :if={process.run_id} navigate={~p"/runs/#{process.run_id}"} class="link">
                  <code>{process.key}</code>
                </.link>
                <code :if={!process.run_id}>{process.key}</code>
              </:col>
              <:col :let={process} label="State">
                {process.state || "-"}
                <span :if={process.orphan?} class="badge badge-error badge-sm">orphaned</span>
              </:col>
              <:col :let={process} label="Age">{age(process.age)}</:col>
              <:col :let={process} label="Platform tools">{Enum.join(process.tools, ", ")}</:col>
            </.table>
          </section>

          <section class="space-y-2">
            <h2 class="text-lg font-semibold">Stage leases</h2>
            <p :if={@live.leases == []} class="text-sm">No stage lease is held.</p>
            <.table
              :if={@live.leases != []}
              id="live-leases-rows"
              table_id="live-leases"
              rows={@live.leases}
              class="table table-sm"
              row_attrs={
                fn lease -> %{"data-lease" => true, "data-orphan" => to_string(lease.orphan?)} end
              }
            >
              <:col :let={lease} label="Run">
                <.link navigate={~p"/runs/#{lease.run_id}"} class="link">
                  <code>{lease.run_id}</code>
                </.link>
              </:col>
              <:col :let={lease} label="Holder"><code>{lease.holder}</code></:col>
              <:col :let={lease} label="Expires">
                {lease.expires_at && Calendar.strftime(lease.expires_at, "%H:%M:%S")}
                <span :if={lease.lapsed?} class="badge badge-warning badge-sm">lapsed</span>
              </:col>
              <:col :let={lease} label="Run state">
                {lease.state || "-"}
                <span :if={lease.orphan?} class="badge badge-error badge-sm">orphaned</span>
              </:col>
            </.table>
          </section>

          <section class="space-y-2">
            <h2 class="text-lg font-semibold">Running sandboxes</h2>
            <p :if={@live.sandboxes == []} class="text-sm">No sandbox is running.</p>
            <.table
              :if={@live.sandboxes != []}
              id="live-sandboxes-rows"
              table_id="live-sandboxes"
              rows={@live.sandboxes}
              class="table table-sm"
              row_attrs={fn sandbox -> %{"data-sandbox" => sandbox.id} end}
            >
              <:col :let={sandbox} label="Sandbox"><code>{sandbox.id}</code></:col>
              <:col :let={sandbox} label="Environment"><code>{sandbox.environment_ref}</code></:col>
              <:col :let={sandbox} label="State">{sandbox.state}</:col>
              <:col :let={sandbox} label="Mechanism">{sandbox.mechanism}</:col>
              <:col :let={sandbox} label="Last request">
                {sandbox.last_request_at && Calendar.strftime(sandbox.last_request_at, "%H:%M:%S")}
              </:col>
            </.table>
          </section>

          <section class="space-y-2">
            <h2 class="text-lg font-semibold">Invariant walls, last 24 hours, latest 200</h2>
            <p :if={@live.walls == []} class="text-sm">No invariant wall in the last 24 hours.</p>
            <.table
              :if={@live.walls != []}
              id="live-walls-rows"
              table_id="live-walls"
              rows={@live.walls}
              class="table table-sm"
              row_attrs={fn wall -> %{"data-wall" => wall.code} end}
            >
              <:col :let={wall} label="Run">
                <.link navigate={~p"/runs/#{wall.run_id}"} class="link"><code>{wall.run_id}</code></.link>
              </:col>
              <:col :let={wall} label="Code"><code>{wall.code}</code></:col>
              <:col :let={wall} label="Detected">
                {Calendar.strftime(wall.detected_at, "%Y-%m-%d %H:%M")}
              </:col>
              <:col :let={wall} label="Repaired in">
                {if wall.repaired_in, do: age(wall.repaired_in), else: "not repaired"}
              </:col>
            </.table>
          </section>
        </div>
      </div>
    </Layouts.admin_page>
    """
  end

  defp kind(:invocation), do: "model invocation"
  defp kind(:stage), do: "stage"
  defp kind(:design_lane), do: "design lane"
  defp kind(:sandbox_watcher), do: "sandbox watcher"

  defp age(nil), do: "-"
  defp age(seconds) when seconds < 60, do: "#{seconds} s"
  defp age(seconds) when seconds < 3600, do: "#{div(seconds, 60)} min"
  defp age(seconds), do: "#{div(seconds, 3600)} h #{rem(div(seconds, 60), 60)} min"
end
