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

  def controller(router \\ quote(do: LagrangeAdminKit.Router)) do
    quote do
      use Phoenix.Controller, formats: [:html, :json]

      import Plug.Conn

      unquote(verified_routes(router))
    end
  end

  def live_view(router \\ quote(do: LagrangeAdminKit.Router)) do
    quote do
      use Phoenix.LiveView

      @before_compile LagrangeAdminWeb.EventGuard

      unquote(html_helpers(router))
    end
  end

  def live_component(router \\ quote(do: LagrangeAdminKit.Router)) do
    quote do
      use Phoenix.LiveComponent

      unquote(html_helpers(router))
    end
  end

  def html(router \\ quote(do: LagrangeAdminKit.Router)) do
    quote do
      use Phoenix.Component

      import Phoenix.Controller,
        only: [get_csrf_token: 0, view_module: 1, view_template: 1]

      unquote(html_helpers(router))
    end
  end

  defp html_helpers(router) do
    quote do
      import Phoenix.HTML
      import LagrangeAdminWeb.CoreComponents

      alias Phoenix.LiveView.JS
      alias LagrangeAdminWeb.Layouts

      unquote(verified_routes(router))
    end
  end

  def verified_routes(router \\ quote(do: LagrangeAdminKit.Router)) do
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
