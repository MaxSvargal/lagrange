defmodule LagrangeBrowser.TestPolicy do
  @moduledoc "A destination policy for the package's tests: web schemes and ports, the test's resolver, private IPv4 classes refused."

  def resolve(url, opts) do
    resolver = Keyword.get(opts, :resolver, fn _host -> {:error, :nxdomain} end)

    with {:ok, uri} <- parse(url),
         {:ok, scheme, port} <- scheme_and_port(uri),
         {:ok, addresses} <- addresses(uri.host, resolver),
         :ok <- allowed(uri.host, addresses) do
      {:ok, %{uri: uri, host: uri.host, port: port, scheme: scheme, address: hd(addresses)}}
    end
  end

  @doc "A resolver answering from `map`, host to address or addresses."
  def resolver(map) do
    fn host ->
      case Map.fetch(map, host) do
        {:ok, address} -> {:ok, List.wrap(address)}
        :error -> {:error, :nxdomain}
      end
    end
  end

  defp parse(url) do
    case URI.parse(url) do
      %URI{host: host} = uri when is_binary(host) and host != "" -> {:ok, uri}
      _ -> {:error, %{kind: :url_unparseable, url: url}}
    end
  end

  defp scheme_and_port(%URI{scheme: "https", port: port}), do: web(:https, port || 443)
  defp scheme_and_port(%URI{scheme: "http", port: port}), do: web(:http, port || 80)

  defp scheme_and_port(%URI{scheme: scheme}),
    do: {:error, %{kind: :scheme_refused, scheme: scheme}}

  defp web(scheme, port) when port in [80, 443], do: {:ok, scheme, port}
  defp web(_scheme, port), do: {:error, %{kind: :port_refused, port: port}}

  defp addresses(host, resolver) do
    case :inet.parse_address(String.to_charlist(host)) do
      {:ok, address} -> {:ok, [address]}
      {:error, _} -> named(host, resolver)
    end
  end

  defp named(host, resolver) do
    case resolver.(host) do
      {:ok, [_ | _] = addresses} -> {:ok, addresses}
      _ -> {:error, %{kind: :host_unresolvable, host: host}}
    end
  end

  defp allowed(host, addresses) do
    case Enum.find_value(addresses, &refused_class/1) do
      nil ->
        :ok

      class ->
        {:error, %{kind: :address_refused, host: host, address: address(addresses), class: class}}
    end
  end

  defp address(addresses), do: addresses |> hd() |> :inet.ntoa() |> to_string()

  @doc "The class this policy refuses `address` as, or `nil`."
  def refused_class({127, _, _, _}), do: :loopback
  def refused_class({10, _, _, _}), do: :private
  def refused_class({172, b, _, _}) when b in 16..31, do: :private
  def refused_class({192, 168, _, _}), do: :private
  def refused_class({169, 254, _, _}), do: :link_local
  def refused_class(_address), do: nil
end
