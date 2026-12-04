defmodule LagrangeAdminWeb.Layouts do
  @moduledoc """
  The admin app's root and signed-out layouts. The signed-in shell is
  `LagrangeAdminWeb.AdminLayout`.
  """
  @moduledoc tier: :internal
  use LagrangeAdminWeb, :html

  embed_templates "layouts/*"

  @doc "The signed-in shell, `LagrangeAdminWeb.AdminLayout.admin/1`."
  defdelegate admin(assigns), to: LagrangeAdminWeb.AdminLayout

  @doc """
  The signed-in shell for a hand-written admin page: `admin/1` without a
  Backpex resource, showing the step-up prompt when the page passes one.
  """
  attr :socket, :any, required: true
  attr :flash, :map, required: true
  attr :sidebar_open, :boolean, required: true
  attr :preferences_manifest, :any, required: true
  attr :current_url, :string, required: true
  attr :fluid?, :boolean, default: false
  attr :step_up, :map, default: nil
  slot :inner_block, required: true

  def admin_page(assigns) do
    ~H"""
    <.admin
      socket={@socket}
      flash={@flash}
      fluid?={@fluid?}
      live_resource={nil}
      sidebar_open={@sidebar_open}
      preferences_manifest={@preferences_manifest}
      current_url={@current_url}
      step_up={@step_up}
    >
      {render_slot(@inner_block)}
    </.admin>
    """
  end

  @doc """
  The signed-out layout: sign-in and enrollment, a single centered card.
  Signed-in screens use `admin.html.heex`, Backpex's app shell.
  """
  attr :flash, :map, required: true, doc: "the map of flash messages"
  attr :title, :string, required: true
  slot :inner_block, required: true

  def app(assigns) do
    ~H"""
    <main class="min-h-screen bg-base-200 flex items-center justify-center px-4 py-12">
      <div class="card w-full max-w-md bg-base-100 shadow-sm">
        <div class="card-body gap-4">
          <p class="text-xs font-semibold uppercase tracking-wide text-base-content/60">
            {Lagrange.Platform.Config.product_name()} admin
          </p>
          <h1 class="card-title text-2xl">{@title}</h1>
          {render_slot(@inner_block)}
        </div>
      </div>
    </main>

    <.flash_group flash={@flash} />
    """
  end

  @doc """
  The flash group, including the disconnected-socket notices.
  """
  attr :flash, :map, required: true, doc: "the map of flash messages"
  attr :id, :string, default: "flash-group", doc: "the optional id of flash container"

  def flash_group(assigns) do
    ~H"""
    <div id={@id} aria-live="polite">
      <.flash kind={:info} flash={@flash} />
      <.flash kind={:error} flash={@flash} />

      <.flash
        id="client-error"
        kind={:error}
        title="We can't find the internet"
        phx-disconnected={show(".phx-client-error #client-error") |> JS.remove_attribute("hidden")}
        phx-connected={hide("#client-error") |> JS.set_attribute({"hidden", ""})}
        hidden
      >
        Attempting to reconnect
        <.icon name="hero-arrow-path" class="ml-1 size-3 motion-safe:animate-spin" />
      </.flash>

      <.flash
        id="server-error"
        kind={:error}
        title="Something went wrong!"
        phx-disconnected={show(".phx-server-error #server-error") |> JS.remove_attribute("hidden")}
        phx-connected={hide("#server-error") |> JS.set_attribute({"hidden", ""})}
        hidden
      >
        Attempting to reconnect
        <.icon name="hero-arrow-path" class="ml-1 size-3 motion-safe:animate-spin" />
      </.flash>
    </div>
    """
  end
end
