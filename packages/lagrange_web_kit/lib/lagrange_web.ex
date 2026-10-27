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
  """

  @endpoint Application.compile_env!(:axonn_web, [LagrangeWeb, :endpoint])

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

  def controller do
    quote do
      use Phoenix.Controller, formats: [:html, :json]

      use Gettext, backend: LagrangeWeb.Gettext

      import Plug.Conn

      unquote(verified_routes())
    end
  end

  def live_view do
    quote do
      use Phoenix.LiveView

      # `:test` only. Routes inside a `live_session` do NOT get their
      # sandbox allowance from here -- `live_session` hooks run first, so the
      # hook is prepended there instead (see the product's `Router`). This covers
      # every LiveView reached outside one.
      if Application.compile_env(:axonn_web, :sql_sandbox) do
        on_mount LagrangeWeb.Live.SandboxHook
      end

      unquote(html_helpers())
    end
  end

  def live_component do
    quote do
      use Phoenix.LiveComponent

      unquote(html_helpers())
    end
  end

  def html do
    quote do
      use Phoenix.Component

      # Import convenience functions from controllers
      import Phoenix.Controller,
        only: [get_csrf_token: 0, view_module: 1, view_template: 1]

      # Include general helpers for rendering HTML
      unquote(html_helpers())
    end
  end

  defp html_helpers do
    quote do
      # Translation
      use Gettext, backend: LagrangeWeb.Gettext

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
  defmacro __using__(which) when is_atom(which) do
    apply(__MODULE__, which, [])
  end
end
