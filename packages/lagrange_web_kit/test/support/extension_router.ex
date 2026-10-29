defmodule LagrangeWeb.Test.RoutedExtension do
  @moduledoc "An extension with a route, for `web-shell/FR-410`."
  @behaviour Lagrange.Extension

  @impl Lagrange.Extension
  def routes do
    quote do
      scope "/fixture", LagrangeWeb do
        pipe_through :browser
        get "/", OrganizationController, :index
      end
    end
  end
end

defmodule LagrangeWeb.Test.RoutedProduct do
  @moduledoc "A product registering `LagrangeWeb.Test.RoutedExtension`."
  use Lagrange.Product

  identity do
    name("Routed")
    currency(:usd)
  end

  extensions do
    extension(LagrangeWeb.Test.RoutedExtension)
  end
end

defmodule LagrangeWeb.Test.Router do
  @moduledoc "A product router that mounts the platform's routes with one call (`web-shell/FR-410`)."
  use Phoenix.Router
  use AshAuthentication.Phoenix.Router
  import Plug.Conn
  import Phoenix.Controller
  import Phoenix.LiveView.Router
  import LagrangeWeb.Shell.Router

  shell_pipelines(otp_app: :lagrange_platform)
  lagrange_routes(product: LagrangeWeb.Test.RoutedProduct)
end
