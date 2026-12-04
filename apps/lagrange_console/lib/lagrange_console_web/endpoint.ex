defmodule LagrangeConsoleWeb.Endpoint do
  @moduledoc "The console's HTTP endpoint."
  use Phoenix.Endpoint, otp_app: :lagrange_console

  @session_options [
    store: :cookie,
    key: "_lagrange_console_key",
    signing_salt: "console session",
    encryption_salt: "console cookie",
    same_site: "Strict",
    secure: true,
    http_only: true
  ]

  socket "/live", Phoenix.LiveView.Socket,
    websocket: [connect_info: [session: @session_options]],
    longpoll: false

  plug Plug.Static,
    at: "/",
    from: :lagrange_console,
    gzip: false,
    only: LagrangeConsoleWeb.static_paths()

  plug Plug.Static,
    at: "/assets/phoenix",
    from: {:phoenix, "priv/static"},
    only: ~w(phoenix.min.js)

  plug Plug.Static,
    at: "/assets/live_view",
    from: {:phoenix_live_view, "priv/static"},
    only: ~w(phoenix_live_view.min.js)

  plug Plug.RequestId
  plug Lagrange.Observability.Ingest.RawBody
  plug Plug.Parsers, parsers: [:urlencoded, :json], pass: ["*/*"], json_decoder: Jason
  plug Plug.MethodOverride
  plug Plug.Head
  plug Plug.Session, @session_options
  plug LagrangeConsoleWeb.Router
end
