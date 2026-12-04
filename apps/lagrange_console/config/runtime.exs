import Config

if config_env() != :test and System.get_env("CONSOLE_HIDE_LAGRANGE") do
  config :lagrange_console, hide_lagrange: System.get_env("CONSOLE_HIDE_LAGRANGE") != "false"
end

if config_env() == :prod do
  for {app, opts} <- Lagrange.Product.Runtime.config(LagrangeConsole.Product, :prod),
      do: config(app, opts)

  config :lagrange_console, LagrangeConsoleWeb.Endpoint,
    url: [
      host: System.fetch_env!("PHX_HOST"),
      port: String.to_integer(System.get_env("PHX_PORT", "443")),
      scheme: "https"
    ],
    http: [ip: {127, 0, 0, 1}, port: String.to_integer(System.get_env("PORT", "4100"))],
    secret_key_base: System.fetch_env!("SECRET_KEY_BASE"),
    pubsub_server: Lagrange.Platform.Config.pubsub(),
    server: true
end
