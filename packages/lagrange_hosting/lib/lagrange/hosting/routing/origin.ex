defmodule Lagrange.Hosting.Routing.Origin do
  @moduledoc """
  Dynamic origin checking for long-lived connections.

  Never replace this with `check_origin: false`, which disables origin validation for
  every WebSocket connection.

  Sourced at connect time: custom domains are attached at runtime, and
  Phoenix's static `check_origin` list is read at boot. So the allowlist
  is read from `DomainRegistration` at connect time:

      check_origin: {Lagrange.Hosting.Routing.Origin, :valid?, []}

  Phoenix hands this a `%URI{}`, not a string; both forms are accepted.

  One indexed lookup per connection attempt; the configured hostnames are checked first.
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
    configured?(host) or listed?(host) or registered?(host)
  end

  def valid?(%URI{}), do: false

  def valid?(origin) when is_binary(origin), do: valid?(URI.parse(origin))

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
      {:error, _reason} -> false
    end
  end

  defp listed?(host), do: host in Lagrange.Config.get_env(:lagrange_web_kit, :domains, [])

  defp configured?(host) do
    :lagrange_hosting
    |> Lagrange.Config.get_env(Routing, [])
    |> Keyword.get(:platform_origins, [])
    |> Enum.any?(&(String.downcase(&1) == host))
  end

  defp normalize(host), do: host |> String.downcase() |> String.trim_trailing(".")
end
