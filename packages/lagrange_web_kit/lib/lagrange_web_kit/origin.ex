defmodule LagrangeWebKit.Origin do
  @moduledoc """
  An endpoint's origin, `scheme://host[:port]`: read from its configuration,
  printed without a default port, and compared for a socket's `check_origin`.
  """
  @moduledoc tier: :public

  @doc """
  The `scheme://host:port` an endpoint configuration describes, or `nil`
  without a host or any port. The port comes from `:url` when it states one
  and from the transport otherwise, as `Phoenix.Endpoint` resolves it.
  """
  @spec of_config(keyword()) :: String.t() | nil
  def of_config(config) when is_list(config) do
    url = Keyword.get(config, :url, [])
    scheme = Keyword.get(url, :scheme) || default_scheme(config)
    host = Keyword.get(url, :host)
    port = Keyword.get(url, :port) || transport_port(config)

    if is_binary(host) and host != "" and is_integer(port) do
      "#{scheme}://#{host}:#{port}"
    end
  end

  def of_config(_other), do: nil

  defp default_scheme(config), do: if(Keyword.get(config, :https), do: "https", else: "http")

  defp transport_port(config) do
    config
    |> Keyword.get(:https)
    |> Kernel.||(Keyword.get(config, :http))
    |> case do
      transport when is_list(transport) -> Keyword.get(transport, :port)
      _other -> nil
    end
  end

  @doc """
  `origin` without its port when the port is its scheme's default: 443 for
  `https`, 80 for `http`. Anything else, including `nil`, comes back
  unchanged.
  """
  @spec without_default_port(String.t() | nil) :: String.t() | nil
  def without_default_port(origin) when is_binary(origin) do
    case URI.parse(origin) do
      %URI{scheme: scheme, port: port, path: nil} when scheme in ["http", "https"] ->
        if port == URI.default_port(scheme),
          do: String.replace_suffix(origin, ":#{port}", ""),
          else: origin

      _other ->
        origin
    end
  end

  def without_default_port(other), do: other

  @doc """
  True when `origin` is `endpoint`'s own: same scheme, host and port, a
  scheme's default port counting as absent. A `check_origin` MFA as
  `{LagrangeWebKit.Origin, :same_origin?, [endpoint]}`.
  """
  @spec same_origin?(URI.t(), module()) :: boolean()
  def same_origin?(%URI{} = origin, endpoint) do
    normalize(origin) == normalize(URI.parse(endpoint.url()))
  end

  @doc """
  True when `origin` is `endpoint`'s own, or an `https` origin on port 443
  whose host is in `:lagrange_web_kit, :domains`. A `check_origin` MFA as
  `{LagrangeWebKit.Origin, :listed?, [endpoint]}`.
  """
  @spec listed?(URI.t(), module()) :: boolean()
  def listed?(%URI{} = origin, endpoint) do
    same_origin?(origin, endpoint) or listed_domain?(origin)
  end

  defp listed_domain?(%URI{scheme: "https", host: host, port: 443}) when is_binary(host) do
    String.downcase(host) in Lagrange.Config.get_env(:lagrange_web_kit, :domains, [])
  end

  defp listed_domain?(_origin), do: false

  defp normalize(%URI{scheme: scheme, host: host, port: port}) when is_binary(scheme) do
    scheme = String.downcase(scheme)
    {scheme, host && String.downcase(host), port || URI.default_port(scheme)}
  end

  defp normalize(_uri), do: :none
end
