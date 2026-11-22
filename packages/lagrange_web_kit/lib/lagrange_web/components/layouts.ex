defmodule LagrangeWeb.Layouts do
  @moduledoc """
  The app's layouts, styled against the token bridge in
  `assets/css/app.css` (precedence rule: `LagrangeWeb.Shell.UI`).
  """
  @moduledoc tier: :public
  use LagrangeWeb, :html
  import LagrangeWeb.Shell.CoreComponents, only: [flash: 1, icon: 1, show: 1, hide: 1]

  # Embeds layouts/*, including the root.html.heex HTML skeleton.
  embed_templates "layouts/*"

  @theme_script ~S|try { const t = localStorage.getItem("phx:theme"); if (t) document.documentElement.setAttribute("data-theme", t) } catch (_) {}|
  @theme_hash LagrangeWebKit.CSP.hash(@theme_script)

  defp theme_script, do: Phoenix.HTML.raw(@theme_script)

  @doc "The `script-src` hash of the root layout's theme script."
  @spec theme_hash() :: String.t()
  def theme_hash, do: @theme_hash

  defp root_extras(assigns) do
    case Lagrange.Platform.Config.root_extras() do
      {module, function} -> apply(module, function, [assigns])
      nil -> ~H""
    end
  end

  @doc """
  The layout for the `ash_authentication_phoenix` pages, replacing the
  library's `live.html.heex`.

  Flash (set by `LagrangeWeb.AuthController` before a redirect) renders in the
  card column, directly above the form, where the person is already looking
  rather than in a corner toast. The page wrapper is the `grid` below, so the
  auth LiveViews' `root_class` overrides are `w-full` (`LagrangeWeb.AuthOverrides`).
  """
  attr :flash, :map, required: true, doc: "the map of flash messages"
  slot :inner_content, required: false

  def auth(assigns) do
    ~H"""
    <div class="grid min-h-screen place-items-center bg-background p-4 text-foreground">
      <div class="w-full max-w-sm">
        <div
          :if={Phoenix.Flash.get(@flash, :info) || Phoenix.Flash.get(@flash, :error)}
          class="mb-4 flex flex-col gap-ax-100"
        >
          <.flash kind={:info} flash={@flash} />
          <.flash kind={:error} flash={@flash} />
        </div>
        {@inner_content}
      </div>
    </div>
    """
  end

  @doc """
  The toast region: flash toasts stacked at the bottom centre of the viewport,
  where React Spectrum 2 places them.

  The strip is `pointer-events-none` and each toast `pointer-events-auto`, so
  the empty part of the region never swallows a click meant for the page.

  ## Examples

      <.flash_group flash={@flash} />
  """
  attr :flash, :map, required: true, doc: "the map of flash messages"
  attr :id, :string, default: "flash-group", doc: "the optional id of flash container"

  def flash_group(assigns) do
    ~H"""
    <div
      id={@id}
      role="region"
      aria-label={gettext("Notifications")}
      aria-live="polite"
      class="pointer-events-none fixed inset-x-0 bottom-ax-300 z-50 mx-auto flex w-full max-w-md flex-col gap-ax-100 px-ax-300"
    >
      <.flash kind={:info} flash={@flash} />
      <.flash kind={:error} flash={@flash} />

      <.flash
        id="client-error"
        kind={:error}
        title={gettext("We can't find the internet")}
        phx-disconnected={show(".phx-client-error #client-error") |> JS.remove_attribute("hidden")}
        phx-connected={hide("#client-error") |> JS.set_attribute({"hidden", ""})}
        hidden
      >
        {gettext("Attempting to reconnect")}
        <.icon name="lucide-loader-circle" class="ml-1 size-3 motion-safe:animate-spin" />
      </.flash>

      <.flash
        id="server-error"
        kind={:error}
        title={gettext("Something went wrong!")}
        phx-disconnected={show(".phx-server-error #server-error") |> JS.remove_attribute("hidden")}
        phx-connected={hide("#server-error") |> JS.set_attribute({"hidden", ""})}
        hidden
      >
        {gettext("Attempting to reconnect")}
        <.icon name="lucide-loader-circle" class="ml-1 size-3 motion-safe:animate-spin" />
      </.flash>
    </div>
    """
  end
end
