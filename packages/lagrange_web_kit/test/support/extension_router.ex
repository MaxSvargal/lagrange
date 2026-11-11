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

  shell_pipelines()
  lagrange_routes(product: LagrangeWeb.Test.RoutedProduct)
end

defmodule LagrangeWeb.Test.AccountRouter do
  @moduledoc "The test endpoint's router: the product's routes and the passkeys page (`web-shell/FR-439`)."
  use Phoenix.Router
  use AshAuthentication.Phoenix.Router
  import Plug.Conn
  import Phoenix.Controller
  import Phoenix.LiveView.Router
  import LagrangeWeb.Shell.Router

  shell_pipelines()
  lagrange_routes(product: LagrangeWeb.Test.RoutedProduct)

  require AshAuthentication.Phoenix.LiveSession

  scope "/" do
    pipe_through :browser

    AshAuthentication.Phoenix.LiveSession.ash_authentication_live_session :passkeys,
      otp_app: :lagrange_kernel,
      on_mount: [{LagrangeWeb.LiveUserAuth, :live_user_required}] do
      live "/account/passkeys", LagrangeWeb.Live.PasskeysLive
    end
  end
end

defmodule LagrangeWeb.Test.BillingProduct do
  @moduledoc "A product registering `Lagrange.Billing.Extension`, for its routes."
  use Lagrange.Product

  identity do
    name("Billed")
    currency(:usd)
  end

  extensions do
    extension(Lagrange.Billing.Extension)
  end
end

defmodule LagrangeWeb.Test.BillingRouter do
  @moduledoc "A product router mounting `LagrangeWeb.Test.BillingProduct`'s routes."
  use Phoenix.Router
  use AshAuthentication.Phoenix.Router
  import Plug.Conn
  import Phoenix.Controller
  import Phoenix.LiveView.Router
  import LagrangeWeb.Shell.Router

  shell_pipelines(otp_app: :lagrange_kernel)
  lagrange_routes(product: LagrangeWeb.Test.BillingProduct)
end

defmodule LagrangeWeb.Test.GroupRouter do
  @moduledoc "A product router leaving out a route group (`web-shell/FR-411`)."
  use Phoenix.Router
  use AshAuthentication.Phoenix.Router
  import Plug.Conn
  import Phoenix.Controller
  import Phoenix.LiveView.Router
  import LagrangeWeb.Shell.Router

  shell_pipelines()
  lagrange_routes(product: LagrangeWeb.Test.RoutedProduct, except: [:organizations])
end
