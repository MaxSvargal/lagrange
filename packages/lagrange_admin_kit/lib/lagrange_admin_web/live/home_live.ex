defmodule LagrangeAdminWeb.HomeLive do
  @moduledoc """
  The admin home screen: where a signed-in operator lands. It shows who is
  signed in, their own latest audit entries (so a sign-in they did not make
  stands out), and the way to each screen.

  A published tier binding the catalog rejects is named here
  (`model-access/FR-028/S2`): it runs on its shipped binding until an
  operator binds the tier again.
  """
  @moduledoc tier: :internal
  use LagrangeAdminWeb, :live_view

  require Ash.Query

  alias Lagrange.Operators.AuditEvent

  @recent 5

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(:page_title, "Admin")
     |> assign(:recent, recent(socket.assigns.current_user))
     |> assign(:stale_tiers, Lagrange.Engine.Profiles.Loader.stale_tiers())}
  end

  defp recent(operator) do
    AuditEvent
    |> Ash.Query.filter(operator_id == ^operator.id)
    |> Ash.Query.sort(inserted_at: :desc)
    |> Ash.Query.limit(@recent)
    |> Ash.read(actor: operator)
    |> case do
      {:ok, events} -> events
      {:error, _error} -> []
    end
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
    >
      <div class="space-y-6">
        <h1 id="signed-in-as" class="text-2xl font-semibold">Signed in as {@current_user.email}</h1>

        <div :if={@stale_tiers != []} id="stale-tiers" role="alert" class="alert alert-warning">
          <div>
            <p class="font-semibold">A tier binding the catalog no longer accepts</p>
            <ul>
              <li :for={row <- @stale_tiers} data-tier={row.name}>
                {row.name} v{row.version}: {row.model} on {row.provider}, but {row.reason}. It
                runs on its shipped binding.
              </li>
            </ul>
            <.link navigate={~p"/agents/tiers"} class="link">Bind it again</.link>
          </div>
        </div>

        <div class="grid gap-4 sm:grid-cols-2">
          <.link navigate={~p"/operators"} class="card bg-base-100 shadow-sm hover:shadow-md">
            <div class="card-body">
              <h2 class="card-title"><.icon name="hero-shield-check" class="size-5" /> Operators</h2>
              <p class="text-base-content/70">Who can sign in to the admin.</p>
            </div>
          </.link>
          <.link navigate={~p"/audit"} class="card bg-base-100 shadow-sm hover:shadow-md">
            <div class="card-body">
              <h2 class="card-title">
                <.icon name="hero-clipboard-document-list" class="size-5" /> Audit log
              </h2>
              <p class="text-base-content/70">Every act by or on an operator.</p>
            </div>
          </.link>
          <.link navigate={~p"/agents"} class="card bg-base-100 shadow-sm hover:shadow-md">
            <div class="card-body">
              <h2 class="card-title"><.icon name="hero-cpu-chip" class="size-5" /> Agents</h2>
              <p class="text-base-content/70">What each agent runs with, and where it comes from.</p>
            </div>
          </.link>
          <.link navigate={~p"/agents/tiers"} class="card bg-base-100 shadow-sm hover:shadow-md">
            <div class="card-body">
              <h2 class="card-title">
                <.icon name="hero-server-stack" class="size-5" /> Model tiers
              </h2>
              <p class="text-base-content/70">Which model and provider each tier runs on.</p>
            </div>
          </.link>
          <.link navigate={~p"/agents/caps"} class="card bg-base-100 shadow-sm hover:shadow-md">
            <div class="card-body">
              <h2 class="card-title"><.icon name="hero-scale" class="size-5" /> Plan caps</h2>
              <p class="text-base-content/70">The highest tier, effort and budget per plan.</p>
            </div>
          </.link>
        </div>

        <.card title="Your latest activity">
          <p :if={@recent == []} class="text-base-content/70">Nothing yet.</p>
          <.table
            :if={@recent != []}
            id="recent-activity-rows"
            table_id="recent-activity"
            rows={@recent}
            class="table table-sm"
          >
            <:col :let={event} label="When">
              {LagrangeAdminWeb.Format.datetime(event.inserted_at)}
            </:col>
            <:col :let={event} label="Action">{event.action}</:col>
            <:col :let={event} label="From">{from(event)}</:col>
          </.table>
          <div class="card-actions justify-end">
            <.link
              navigate={~p"/audit?#{%{"filters" => %{"operator_id" => @current_user.id}}}"}
              class="link"
            >
              All of your activity
            </.link>
          </div>
        </.card>
      </div>
    </Layouts.admin>
    """
  end

  defp from(%{metadata: %{} = metadata}),
    do: metadata["ip"] || metadata[:ip] || "—"

  defp from(_event), do: "—"
end
