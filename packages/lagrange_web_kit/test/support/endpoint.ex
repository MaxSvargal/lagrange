defmodule LagrangeWebKit.TestEndpoint do
  @moduledoc "The smallest endpoint a LiveView needs to mount in the kit's tests."
  use Phoenix.Endpoint, otp_app: :lagrange_web_kit

  @session_options [store: :cookie, key: "_kit_test", signing_salt: "kit-test-salt"]

  socket("/live", Phoenix.LiveView.Socket, websocket: [connect_info: [session: @session_options]])

  plug(Plug.Session, @session_options)
end
