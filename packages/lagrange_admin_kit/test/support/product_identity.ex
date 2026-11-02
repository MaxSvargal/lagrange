defmodule LagrangeAdminKit.Test.ProductLayouts do
  @moduledoc "A product's own layouts on the platform's routes (`web-shell/FR-411`)."
  use Phoenix.Component

  def root(assigns) do
    ~H"""
    <!DOCTYPE html>
    <html data-layout="product-root">
      <head><meta name="csrf-token" content={Phoenix.Controller.get_csrf_token()} /></head>
      <body>{@inner_content}</body>
    </html>
    """
  end

  def auth(assigns) do
    ~H"""
    <main data-layout="product-auth">
      <p data-flash="error">{Phoenix.Flash.get(@flash, :error)}</p>
      <p data-flash="info">{Phoenix.Flash.get(@flash, :info)}</p>
      {@inner_content}
    </main>
    """
  end
end

defmodule LagrangeAdminKit.Test.ProductOverrides do
  @moduledoc "A product's own overrides on the platform's auth pages (`web-shell/FR-411`)."
  use AshAuthentication.Phoenix.Overrides

  override AshAuthentication.Phoenix.Components.SignIn do
    set(:root_class, "product-sign-in")
  end
end

defmodule LagrangeAdminKit.Test.HeldLive do
  @moduledoc "A LiveView only a signed-in person reaches, to be revoked from."
  use Phoenix.LiveView

  def render(assigns), do: ~H"<p>held</p>"
end

defmodule LagrangeAdminKit.Test.RoutedProduct do
  @moduledoc "The product these routers name, since a host compiles them before its own."
  use Lagrange.Product

  identity do
    name("Routed")
    currency(:usd)
  end
end

defmodule LagrangeAdminKit.Test.IdentityRouter do
  @moduledoc "A product's router on the given `lagrange_routes/1` options, with a held page."
  defmacro __using__(routes) do
    routes = [{:product, LagrangeAdminKit.Test.RoutedProduct} | routes]

    quote do
      use Phoenix.Router
      use AshAuthentication.Phoenix.Router
      import AshAuthentication.Phoenix.LiveSession
      import Plug.Conn
      import Phoenix.Controller
      import Phoenix.LiveView.Router
      import LagrangeWeb.Shell.Router

      shell_pipelines()
      lagrange_routes(unquote(routes))

      ash_authentication_live_session :member,
        otp_app: :lagrange_kernel,
        on_mount: [{LagrangeWeb.Shell.Hooks, :member}] do
        scope "/" do
          pipe_through :browser
          live "/held", LagrangeAdminKit.Test.HeldLive
        end
      end
    end
  end
end

defmodule LagrangeAdminKit.Test.ProductRouter do
  @moduledoc "Passes the product's layouts and overrides (`web-shell/FR-411`)."
  use LagrangeAdminKit.Test.IdentityRouter,
    layouts: LagrangeAdminKit.Test.ProductLayouts,
    auth_overrides: [LagrangeAdminKit.Test.ProductOverrides]
end

defmodule LagrangeAdminKit.Test.PanelRouter do
  @moduledoc "Passes no options, so the identity forms stay on the front door's panel."
  use LagrangeAdminKit.Test.IdentityRouter, []
end

defmodule LagrangeAdminKit.Test.IdentityEndpoint do
  @moduledoc "An endpoint's plugs on the given router, the way a product's are."
  defmacro __using__(router: router) do
    quote do
      @session [store: :cookie, key: "_product", signing_salt: "product-test", same_site: "Lax"]

      socket "/live", Phoenix.LiveView.Socket,
        websocket: [connect_info: [session: @session]],
        longpoll: false

      plug Plug.Parsers, parsers: [:urlencoded, :multipart, :json], json_decoder: Jason
      plug Plug.Session, @session
      plug unquote(router)
    end
  end
end

defmodule LagrangeAdminKit.Test.ProductEndpoint do
  @moduledoc false
  use Phoenix.Endpoint, otp_app: :lagrange_admin_kit
  use LagrangeAdminKit.Test.IdentityEndpoint, router: LagrangeAdminKit.Test.ProductRouter
end

defmodule LagrangeAdminKit.Test.PanelEndpoint do
  @moduledoc false
  use Phoenix.Endpoint, otp_app: :lagrange_admin_kit
  use LagrangeAdminKit.Test.IdentityEndpoint, router: LagrangeAdminKit.Test.PanelRouter
end
