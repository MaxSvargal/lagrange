defmodule Lagrange.TestKitWeb.Fixture.ScreenLayout do
  @moduledoc "The bare layout the fixture's screens draw in, and Backpex's translator."
  use Phoenix.Component

  @doc false
  def translate({message, bindings}),
    do:
      Enum.reduce(
        bindings,
        message,
        &String.replace(&2, "%{#{elem(&1, 0)}}", to_string(elem(&1, 1)))
      )

  @doc false
  def screen(assigns) do
    ~H"""
    <main>
      <Backpex.HTML.Layout.flash_messages flash={@flash} />
      {render_slot(@inner_block)}
    </main>
    """
  end
end

defmodule Lagrange.TestKitWeb.Fixture.ScreenRouter do
  @moduledoc "The fixture product's screens, behind sign-in."
  use Phoenix.Router
  use AshAuthentication.Phoenix.Router
  import Plug.Conn
  import Phoenix.Controller
  import Phoenix.LiveView.Router
  import LagrangeWeb.Shell.Router

  shell_pipelines()
  lagrange_screens(paths: ["test/support/fixture/screens"])
end

defmodule Lagrange.TestKitWeb.Fixture.ScreenEndpoint do
  @moduledoc "The endpoint serving the fixture product's screens."
  use Phoenix.Endpoint, otp_app: :lagrange_test_kit_web

  @session [store: :cookie, key: "_fixture_screens", signing_salt: "fixture-screens"]

  socket("/live", Phoenix.LiveView.Socket, websocket: [connect_info: [session: @session]])

  plug(Plug.Session, @session)
  plug(Lagrange.TestKitWeb.Fixture.ScreenRouter)
end
