defmodule LagrangeWeb.InternalEndpoint do
  @moduledoc """
  A second endpoint carrying only the `ask` gate, bound to loopback.

  ## Why a separate endpoint rather than a route on the main one

  The route existed on the product's `Endpoint` first, and that is wrong in a way a
  route definition cannot fix. In production the main endpoint binds
  `{0, 0, 0, 0, 0, 0, 0, 0}` — every interface — because it serves Studio to the
  public. A path on it is a *public* path, whatever the router comment says.

  The contract's obligation is "bind to loopback; never externally routable".
  Binding is the only mechanism that enforces it: an
  unauthenticated endpoint reachable from the internet is one an attacker can
  use to probe which hostnames the platform serves, and to drive
  `AuthorizationRecord` growth at will.

  Caddy is co-located with the platform, so loopback is sufficient for the only
  caller that exists.

  ## Refuses to boot rather than warning

  `LagrangeWeb.InternalEndpoint.Guard` raises when the configured bind address is
  not loopback. A warning would be read after an incident; this has to prevent
  one — the same reasoning as `005`'s `hardening_available` admission gate.
  """
  @moduledoc tier: :public
  use Phoenix.Endpoint, otp_app: :lagrange_web_kit

  plug LagrangeWebKit.Serving

  # ⚠️ Without this plug the gate refuses EVERY hostname, tenant registrations
  # included.
  #
  # A Phoenix router does not fetch params, so without it `conn.params` is
  # empty and `TlsAuthorizationController.authorize/2` hits its catch-all 403
  # without consulting the product's `Routing`.
  #
  # Only the query is fetched, no `Plug.Parsers`: this is one bodyless GET on
  # the TLS handshake path of every first connection.
  plug :fetch_ask_query_params

  plug :route

  @doc false
  def fetch_ask_query_params(conn, _opts), do: Plug.Conn.fetch_query_params(conn)

  @doc false
  def route(conn, _opts) do
    router = config(:router)
    router.call(conn, router.init([]))
  end
end
