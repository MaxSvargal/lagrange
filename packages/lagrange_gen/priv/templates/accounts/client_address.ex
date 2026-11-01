defmodule MyAppWeb.ClientAddress do
  @moduledoc """
  The address a request came from, read by
  `LagrangeApp.RemoteIp` with `config :my_app, :trusted_proxies`, CIDR
  strings; unset, loopback and the private networks.
  """

  def client(conn) do
    trusted = Application.get_env(:my_app, :trusted_proxies, LagrangeApp.RemoteIp.private())
    LagrangeApp.RemoteIp.client(conn, trusted)
  end
end
