defmodule Lagrange.Hosting.Routing.Origin do
  @moduledoc """
  Dynamic origin checking for long-lived connections.

  `check_origin: false` would disable origin validation for every
  WebSocket connection, opening cross-origin hijacking against every
  tenant, so this must never be taken as a shortcut. A test that only
  checked registered origins would also pass against
  `check_origin: false`, so the suite asserts unregistered origins are
  rejected too.

  Sourced at connect time: custom domains are attached at runtime, and
  Phoenix's static `check_origin` list is read at boot. So the allowlist
  is read from `DomainRegistration` at connect time:

      check_origin: {Lagrange.Hosting.Routing.Origin, :valid?, []}

  Phoenix hands this a `%URI{}`, not a string --
  `Phoenix.Socket.Transport.check_origin/5` calls the MFA with the
  parsed struct. Accepting only a binary would refuse every origin: a
  total, silent outage of long-lived connections. Both forms are
  accepted here.

  One indexed lookup per connection attempt, not per message: the same
  query the `ask` endpoint makes. The configured check runs first:
  Studio's hostname is the busiest origin and has no
  `DomainRegistration`, and a database-first order would let an
  unregistered origin spend a pooled connection per handshake. The
  configured list is a boot-time keyword list of a handful of hostnames.
  """
  @moduledoc tier: :public
  alias Lagrange.Hosting.Routing

  @doc """
  Whether `origin` is a registered domain of an active tenant.

  Shaped for Phoenix's `check_origin` MFA, which passes the parsed
  origin and expects a bare boolean. A binary is accepted too, because
  an origin is a string everywhere else in this system.
  """
  @spec valid?(URI.t() | String.t()) :: boolean()
  def valid?(origin)

  def valid?(%URI{host: host, scheme: scheme}) when is_binary(host) and is_binary(scheme) do
    host = normalize(host)
    configured?(host) or registered?(host)
  end

  # A URI with no host or no scheme identifies nothing. `URI.parse("evil.com")`
  # is one of these: it has neither, so a bare hostname is refused rather than
  # being read as a host.
  def valid?(%URI{}), do: false

  def valid?(origin) when is_binary(origin), do: valid?(URI.parse(origin))

  # Anything else cannot be validated, so it is refused. This clause
  # exists so a change upstream fails closed rather than raising into a
  # socket handshake.
  def valid?(_other), do: false

  @doc false
  @spec studio_origins() :: [String.t()]
  def studio_origins do
    routing = Lagrange.Config.get_env(:lagrange_hosting, Routing, [])

    hosts = [routing[:platform_host] | Keyword.get(routing, :platform_origins, [])]

    Enum.uniq(endpoint_url() ++ for(host <- hosts, is_binary(host), do: "https://" <> host))
  end

  defp endpoint_url do
    endpoint = Lagrange.Config.get_env(:lagrange_web_kit, :endpoint)

    if endpoint && Process.whereis(endpoint), do: [endpoint.url()], else: []
  end

  defp registered?(host) do
    case Lagrange.Hosting.Routing.HostResolution.resolve(host) do
      {:ok, _resolution} -> true
      # Includes `:tenant_inactive`: a suspended tenant's domain is not
      # a valid origin.
      {:error, _reason} -> false
    end
  end

  # Studio's own hostnames, which have no `DomainRegistration` -- the platform
  # is not a tenant. Configured rather than derived, because the platform's
  # public hostname is a deployment fact.
  defp configured?(host) do
    :lagrange_hosting
    |> Lagrange.Config.get_env(Routing, [])
    |> Keyword.get(:platform_origins, [])
    |> Enum.any?(&(String.downcase(&1) == host))
  end

  defp normalize(host), do: host |> String.downcase() |> String.trim_trailing(".")
end
