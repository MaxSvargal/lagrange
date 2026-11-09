defmodule LagrangeAdminWeb do
  @moduledoc """
  The entrypoint for the admin web interface: `use LagrangeAdminWeb, :controller`,
  `:html`, `:live_view` and so on. Keep the quoted blocks to imports, uses
  and aliases.
  """
  @moduledoc tier: :public
  use Boundary, check: [in: false, out: false]

  @endpoint Application.compile_env!(:lagrange_admin_kit, :endpoint)

  @doc "The product's admin endpoint, which mounts the kit (`LagrangeAdminKit.Endpoint`)."
  @spec endpoint() :: module()
  def endpoint, do: Application.fetch_env!(:lagrange_admin_kit, :endpoint)

  def static_paths, do: ~w(assets fonts images favicon.ico robots.txt)

  def router do
    quote do
      use Phoenix.Router, helpers: false

      # Connection and controller functions for pipelines
      import Plug.Conn
      import Phoenix.Controller
      import Phoenix.LiveView.Router
    end
  end

  def channel do
    quote do
      use Phoenix.Channel
    end
  end

  def controller(router \\ LagrangeAdminKit.Router) do
    quote do
      use Phoenix.Controller, formats: [:html, :json]

      import Plug.Conn

      unquote(verified_routes(router))
    end
  end

  def live_view(router \\ LagrangeAdminKit.Router) do
    quote do
      use Phoenix.LiveView

      # No event takes the page down.
      @before_compile LagrangeAdminWeb.EventGuard

      unquote(html_helpers(router))
    end
  end

  def live_component(router \\ LagrangeAdminKit.Router) do
    quote do
      use Phoenix.LiveComponent

      unquote(html_helpers(router))
    end
  end

  def html(router \\ LagrangeAdminKit.Router) do
    quote do
      use Phoenix.Component

      # Import convenience functions from controllers
      import Phoenix.Controller,
        only: [get_csrf_token: 0, view_module: 1, view_template: 1]

      # Include general helpers for rendering HTML
      unquote(html_helpers(router))
    end
  end

  defp html_helpers(router) do
    quote do
      # HTML escaping functionality
      import Phoenix.HTML
      # Core UI components
      import LagrangeAdminWeb.CoreComponents

      # Common modules used in templates
      alias Phoenix.LiveView.JS
      alias LagrangeAdminWeb.Layouts

      # Routes generation with the ~p sigil
      unquote(verified_routes(router))
    end
  end

  def verified_routes(router \\ LagrangeAdminKit.Router) do
    quote do
      use Phoenix.VerifiedRoutes,
        endpoint: unquote(@endpoint),
        router: unquote(router),
        statics: LagrangeAdminWeb.static_paths()
    end
  end

  @doc """
  When used, dispatch to the appropriate controller/view/etc. A product's
  module passes its own router, `use LagrangeAdminWeb, {:live_view, router: R}`,
  so its `~p` paths are verified against its routes; the kit's are verified
  against `LagrangeAdminKit.Router`.
  """
  defmacro __using__(which) when is_atom(which) do
    apply(__MODULE__, which, [])
  end

  defmacro __using__({which, router: router}) when is_atom(which) do
    apply(__MODULE__, which, [router])
  end
end
