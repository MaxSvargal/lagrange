defmodule LagrangeWeb do
  use Boundary, deps: [LagrangeWebKit], exports: :all

  @moduledoc """
  The entrypoint for defining your web interface, such
  as controllers, components, channels, and so on.

  This can be used in your application as:

      use LagrangeWeb, :controller
      use LagrangeWeb, :html

  The definitions below will be executed for every controller,
  component, etc, so keep them short and clean, focused
  on imports, uses and aliases.

  Do NOT define functions inside the quoted expressions
  below. Instead, define additional modules and import
  those modules here.

  A module outside the kit translates with the backend `config
  :lagrange_web_kit, gettext:` names, and the kit's own with `LagrangeWeb.Gettext`.
  """
  @moduledoc tier: :public

  @endpoint Application.compile_env!(:lagrange_web_kit, :endpoint)
  @gettext Application.compile_env(:lagrange_web_kit, :gettext, LagrangeWeb.Gettext)

  def static_paths, do: ~w(assets fonts images favicon.ico robots.txt)

  def router do
    quote do
      use Phoenix.Router, helpers: false

      # Import common connection and controller functions to use in pipelines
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

  def controller(gettext \\ LagrangeWeb.Gettext) do
    quote do
      use Phoenix.Controller, formats: [:html, :json]

      use Gettext, backend: unquote(gettext)

      import Plug.Conn

      unquote(verified_routes())
    end
  end

  def live_view(gettext \\ LagrangeWeb.Gettext) do
    quote do
      use Phoenix.LiveView

      # `:test` only. Routes inside a `live_session` do NOT get their
      # sandbox allowance from here -- `live_session` hooks run first, so the
      # hook is prepended there instead (see the product's `Router`). This covers
      # every LiveView reached outside one.
      if Application.compile_env(:lagrange_web_kit, :sql_sandbox) do
        on_mount LagrangeWeb.Live.SandboxHook
      end

      unquote(html_helpers(gettext))
    end
  end

  def live_component(gettext \\ LagrangeWeb.Gettext) do
    quote do
      use Phoenix.LiveComponent

      unquote(html_helpers(gettext))
    end
  end

  def html(gettext \\ LagrangeWeb.Gettext) do
    quote do
      use Phoenix.Component

      # Import convenience functions from controllers
      import Phoenix.Controller,
        only: [get_csrf_token: 0, view_module: 1, view_template: 1]

      # Include general helpers for rendering HTML
      unquote(html_helpers(gettext))
    end
  end

  defp html_helpers(gettext) do
    quote do
      use Gettext, backend: unquote(gettext)

      # HTML escaping functionality
      import Phoenix.HTML
      use LagrangeWeb.Shell.UI
      import LagrangeWeb.Shell.CoreComponents

      # Common modules used in templates
      alias Phoenix.LiveView.JS
      alias LagrangeWeb.Layouts

      # Routes generation with the ~p sigil
      unquote(verified_routes())
    end
  end

  def verified_routes do
    quote do
      use Phoenix.VerifiedRoutes,
        endpoint: unquote(@endpoint),
        router: LagrangeWebKit.Routes,
        statics: LagrangeWeb.static_paths()
    end
  end

  @doc """
  When used, dispatch to the appropriate controller/view/etc.
  """
  defmacro __using__(which) when which in [:controller, :live_view, :live_component, :html],
    do: apply(__MODULE__, which, [gettext(__CALLER__.module)])

  defmacro __using__(which) when is_atom(which) do
    apply(__MODULE__, which, [])
  end

  defp gettext(module) do
    if hd(Module.split(module)) in ~w(LagrangeWeb LagrangeWebKit),
      do: LagrangeWeb.Gettext,
      else: @gettext
  end
end
