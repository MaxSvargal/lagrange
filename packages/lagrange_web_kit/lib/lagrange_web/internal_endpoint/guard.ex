defmodule LagrangeWeb.InternalEndpoint.Guard do
  @moduledoc """
  Refuses to start the `ask` endpoint on a non-loopback address.

  The endpoint is unauthenticated, since Caddy calls it mid-handshake, so its
  safety rests on being unreachable from outside the host. A wrong bind would
  still appear to work while letting anyone probe served hostnames and drive
  unbounded `AuthorizationRecord` writes, so this raises rather than warns.
  """
  @moduledoc tier: :extension

  @loopback_v4 {127, 0, 0, 1}
  @loopback_v6 {0, 0, 0, 0, 0, 0, 0, 1}

  @doc """
  Raises unless `config` binds to loopback. Returns it unchanged otherwise.
  """
  @spec verify!(keyword()) :: keyword()
  def verify!(config) do
    ip = get_in(config, [:http, :ip])

    if !loopback?(ip) do
      raise """
      LagrangeWeb.InternalEndpoint would bind to #{inspect(ip)}, which is not loopback.

      This endpoint answers Caddy's certificate-authorization query and is
      unauthenticated by construction -- Caddy has no credential to present
      mid-handshake. Its only protection is being unreachable from outside the
      host (006 research R2).

      Bound elsewhere it still works: certificates issue, tests pass, nothing
      looks wrong. What changes is that anyone can probe which hostnames the
      platform serves and drive unbounded authorization-record writes.

      Set `ip: {127, 0, 0, 1}` (or `{0, 0, 0, 0, 0, 0, 0, 1}`), or run the proxy
      on the same host, which is the deployment this assumes.
      """
    end

    config
  end

  @doc "Whether an address is loopback."
  @spec loopback?(term()) :: boolean()
  def loopback?(@loopback_v4), do: true
  def loopback?(@loopback_v6), do: true
  def loopback?(_other), do: false
end
