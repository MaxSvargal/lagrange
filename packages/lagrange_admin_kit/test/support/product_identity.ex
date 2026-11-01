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

defmodule LagrangeAdminKit.Test.ProductRouter do
  @moduledoc "A product's router passing its layouts and overrides (`web-shell/FR-411`)."
  use Phoenix.Router
  use AshAuthentication.Phoenix.Router
  import Plug.Conn
  import Phoenix.Controller
  import Phoenix.LiveView.Router
  import LagrangeWeb.Shell.Router

  shell_pipelines()

  lagrange_routes(
    layouts: LagrangeAdminKit.Test.ProductLayouts,
    auth_overrides: [LagrangeAdminKit.Test.ProductOverrides]
  )
end

defmodule LagrangeAdminKit.Test.ProductEndpoint do
  @moduledoc "The endpoint `LagrangeAdminKit.Test.ProductRouter` is mounted on."
  use Phoenix.Endpoint, otp_app: :lagrange_admin_kit

  @session [store: :cookie, key: "_product", signing_salt: "product-test", same_site: "Lax"]

  socket "/live", Phoenix.LiveView.Socket,
    websocket: [connect_info: [session: @session]],
    longpoll: false

  plug Plug.Parsers, parsers: [:urlencoded, :multipart, :json], json_decoder: Jason
  plug Plug.Session, @session
  plug LagrangeAdminKit.Test.ProductRouter
end
