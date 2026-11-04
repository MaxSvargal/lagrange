defmodule LagrangeWeb.Test.ScreenRouter do
  @moduledoc "A product router mounting the fixture screens behind sign-in."
  use Phoenix.Router
  use AshAuthentication.Phoenix.Router
  import AshAuthentication.Phoenix.LiveSession
  import Backpex.Router
  import Plug.Conn
  import Phoenix.Controller
  import Phoenix.LiveView.Router
  import LagrangeWeb.Shell.Router

  shell_pipelines()

  scope "/" do
    pipe_through([:browser, :require_member])
    backpex_routes()

    ash_authentication_live_session :lagrange_screens,
      otp_app: :lagrange_kernel,
      on_mount: [
        {LagrangeWeb.Shell.Hooks, :member},
        {LagrangeWeb.Shell.Hooks, :locale},
        Backpex.InitAssigns
      ] do
      live_resources("/catalog/units", LagrangeWeb.Test.Screens.Units, as: :units)
      live_resources("/catalog/items", LagrangeWeb.Test.Screens.Items, as: :items)
    end
  end
end

defmodule LagrangeWeb.Test.ScreenEndpoint do
  @moduledoc "The endpoint the screen tests draw on."
  use Boundary, top_level?: true, check: [in: false, out: false]
  use Phoenix.Endpoint, otp_app: :lagrange_web_kit

  @session_options [store: :cookie, key: "_screen_test", signing_salt: "screen-test-salt"]

  socket("/live", Phoenix.LiveView.Socket, websocket: [connect_info: [session: @session_options]])

  plug(Plug.Session, @session_options)
  plug(LagrangeWeb.Test.ScreenRouter)
end
