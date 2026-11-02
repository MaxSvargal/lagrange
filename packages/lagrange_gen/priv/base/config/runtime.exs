import Config

# Each deployment signs its sessions with its own key; a production boot
# without one generates a key, so its sessions end at a restart.
case System.get_env("LAGRANGE_SECRET_KEY_BASE") do
  nil ->
    if config_env() == :prod do
      config :my_app, MyAppWeb.Endpoint,
        secret_key_base: Base.encode64(:crypto.strong_rand_bytes(48))
    end

  secret ->
    config :my_app, MyAppWeb.Endpoint, secret_key_base: secret
end
