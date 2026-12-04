defmodule Lagrange.Http.Destination do
  @moduledoc """
  Where an outbound request is allowed to go, decided before it leaves this
  host (`webhooks/FR-002`, `webhooks/FR-003`). A design reference fetch and a
  webhook delivery both ask here.

  Discovery hands this platform a hostname chosen by a search engine, and a
  redirect can send it anywhere; both are attacker reachable. A fetch that
  follows them unguarded makes requests from inside the network against
  addresses no external caller can reach -- cloud metadata, a private
  database, a local admin port. An address class check guards against any
  host, including one nobody has seen before, which a fixed allowlist could
  not.

  A host may resolve to several addresses, and every one of them is checked;
  if any is disallowed, the name is refused. The refusal names the class --
  "resolves to our own network", "unreachable", "malformed" -- so an operator
  knows which. `resolve/2` takes an injectable `:resolver`, or reads one from
  `config :lagrange_kernel, Lagrange.Http.Destination, resolver:`, so a refused address can
  be attempted directly rather than only observed as absent.
  """
  @moduledoc tier: :public

  import Bitwise, only: [band: 2]

  @type refusal ::
          %{kind: :url_unparseable, url: String.t()}
          | %{kind: :scheme_refused, scheme: String.t() | nil}
          | %{kind: :port_refused, port: :inet.port_number()}
          | %{kind: :host_unresolvable, host: String.t()}
          | %{kind: :address_refused, host: String.t(), address: String.t(), class: atom()}

  @type destination :: %{
          uri: URI.t(),
          host: String.t(),
          port: :inet.port_number(),
          scheme: :http | :https,
          address: :inet.ip_address()
        }

  @doc """
  The destination a fetch may connect to, or why it may not.

  On success the caller connects to `address` and sends `host` as the `Host:`
  header and the TLS SNI. Returning the
  resolved address rather than the name means the caller connects to exactly
  what was approved.
  """
  @spec resolve(String.t(), keyword()) :: {:ok, destination()} | {:error, refusal()}
  def resolve(url, opts \\ []) when is_binary(url) do
    resolver = Keyword.get_lazy(opts, :resolver, &configured_resolver/0)

    with {:ok, uri} <- parse(url),
         {:ok, scheme, port} <- scheme_and_port(uri),
         {:ok, addresses} <- resolve_host(uri.host, resolver),
         :ok <- refuse_disallowed(uri.host, addresses) do
      {:ok,
       %{
         uri: uri,
         host: uri.host,
         port: port,
         scheme: scheme,
         address: hd(addresses)
       }}
    end
  end

  @doc """
  The address a client of another protocol (an SMTP connection) may connect
  to for the bare name `host`, or why it may not: every address the name
  resolves to is checked as `resolve/2` checks a URL's. The caller connects
  to the address and keeps `host` for the TLS SNI and name check.
  """
  @spec address(String.t(), keyword()) :: {:ok, :inet.ip_address()} | {:error, refusal()}
  def address(host, opts \\ []) when is_binary(host) do
    resolver = Keyword.get_lazy(opts, :resolver, &configured_resolver/0)

    with {:ok, addresses} <- resolve_host(host, resolver),
         :ok <- refuse_disallowed(host, addresses) do
      {:ok, hd(addresses)}
    end
  end

  @doc "A refusal in words, naming its class."
  @spec describe(refusal()) :: String.t()
  def describe(%{kind: :address_refused, host: host, class: class}),
    do: "#{host} resolves to a #{String.replace(to_string(class), "_", " ")} address"

  def describe(%{kind: :port_refused, port: port}),
    do: "port #{port} is not allowed; use 80 or 443"

  def describe(%{kind: :scheme_refused, scheme: scheme}),
    do: "scheme #{inspect(scheme)} is not allowed; use https or http"

  def describe(%{kind: :host_unresolvable, host: host}), do: "#{host} does not resolve"
  def describe(%{kind: :url_unparseable, url: url}), do: "#{inspect(url)} is not a URL"

  @doc """
  The class of an address this platform must not reach, or `nil`.

  Exported so a test can enumerate the classes rather than restate them.
  """
  @spec refused_class(:inet.ip_address()) :: atom() | nil
  # ⚠️ IPv4-mapped IPv6 first: `::ffff:127.0.0.1` is loopback, and a check that
  # never unwrapped it would approve every refused v4 address spelled this way.
  def refused_class({0, 0, 0, 0, 0, 0xFFFF, ab, cd}) do
    refused_class({div(ab, 256), rem(ab, 256), div(cd, 256), rem(cd, 256)})
  end

  def refused_class({127, _, _, _}), do: :loopback
  def refused_class({10, _, _, _}), do: :private
  def refused_class({172, b, _, _}) when b >= 16 and b <= 31, do: :private
  def refused_class({192, 168, _, _}), do: :private
  def refused_class({169, 254, _, _}), do: :link_local
  def refused_class({100, b, _, _}) when b >= 64 and b <= 127, do: :carrier_grade_nat
  def refused_class({a, _, _, _}) when a >= 224 and a <= 239, do: :multicast
  def refused_class({0, _, _, _}), do: :unspecified
  def refused_class({255, 255, 255, 255}), do: :broadcast
  # 240.0.0.0/4. Not routable, and a destination in it is either a
  # misconfiguration or someone probing what this guard covers.
  def refused_class({a, _, _, _}) when a >= 240, do: :reserved
  def refused_class({192, 0, 0, _}), do: :reserved
  def refused_class({192, 0, 2, _}), do: :reserved
  # TEST-NET-2 and TEST-NET-3, the siblings of the TEST-NET-1 above. Kept for
  # the same reason: a destination in one is a misconfiguration or a probe.
  def refused_class({198, 51, 100, _}), do: :reserved
  def refused_class({203, 0, 113, _}), do: :reserved
  # 198.18.0.0/15, RFC 2544 benchmarking.
  def refused_class({198, b, _, _}) when b in [18, 19], do: :reserved
  # 192.88.99.0/24, the deprecated 6to4 relay anycast address.
  def refused_class({192, 88, 99, _}), do: :reserved

  def refused_class({0, 0, 0, 0, 0, 0, 0, 0}), do: :unspecified
  def refused_class({0, 0, 0, 0, 0, 0, 0, 1}), do: :loopback
  def refused_class({a, _, _, _, _, _, _, _}) when band(a, 0xFFC0) == 0xFE80, do: :link_local
  def refused_class({a, _, _, _, _, _, _, _}) when band(a, 0xFE00) == 0xFC00, do: :unique_local
  def refused_class({a, _, _, _, _, _, _, _}) when band(a, 0xFF00) == 0xFF00, do: :multicast

  # ⚠️ Other v4-in-v6 encodings are refused whole, not unwrapped, so
  # `64:ff9b::a9fe:a9fe` (the metadata endpoint behind NAT64) is refused.

  # 64:ff9b::/32 -- the well-known NAT64 prefix (RFC 6052) and its local-use
  # sibling 64:ff9b:1::/48 (RFC 8215).
  def refused_class({0x0064, 0xFF9B, _, _, _, _, _, _}), do: :ipv4_embedded

  # 2002::/16, 6to4: the v4 address sits in the second and third groups.
  def refused_class({0x2002, _, _, _, _, _, _, _}), do: :ipv4_embedded

  # 2001:0::/32, Teredo. NOT all of 2001::/16, which is ordinary global unicast.
  def refused_class({0x2001, 0x0000, _, _, _, _, _, _}), do: :ipv4_embedded

  # 2001:db8::/32, documentation. Not an embedding, but the same "nobody meant
  # to route here" as the TEST-NETs above.
  def refused_class({0x2001, 0x0DB8, _, _, _, _, _, _}), do: :reserved

  # ⚠️ LAST of the v6 clauses, and it must stay last: `::` and `::1` are both
  # of this shape and are named above, where they belong. Everything else in
  # `::/96` is the deprecated IPv4-compatible form -- `::127.0.0.1`.
  def refused_class({0, 0, 0, 0, 0, 0, _, _}), do: :ipv4_embedded

  def refused_class(_address), do: nil

  @doc """
  Every class `refused_class/1` names, so a test can assert totality over the
  set rather than restating it.
  """
  @spec refused_classes() :: [atom()]
  def refused_classes do
    [
      :loopback,
      :private,
      :link_local,
      :carrier_grade_nat,
      :multicast,
      :unspecified,
      :broadcast,
      :reserved,
      :unique_local,
      :ipv4_embedded
    ]
  end

  defp parse(url) do
    case URI.parse(url) do
      %URI{host: host} = uri when is_binary(host) and host != "" -> {:ok, uri}
      _ -> {:error, %{kind: :url_unparseable, url: url}}
    end
  end

  defp scheme_and_port(%URI{scheme: "https", port: port}), do: web_port(:https, port || 443)
  defp scheme_and_port(%URI{scheme: "http", port: port}), do: web_port(:http, port || 80)

  # ⚠️ Every other scheme is refused; the closed set keeps `file://`,
  # `gopher://` and anything unforeseen from being allowed by omission.
  defp scheme_and_port(%URI{scheme: scheme}),
    do: {:error, %{kind: :scheme_refused, scheme: scheme}}

  # ⚠️ Ports 80 and 443 only: discovery and redirects choose the port freely, so
  # any other port lets an untrusted chooser probe a service (`:22`, `:6379`) on
  # an approved address. The configured API bases are default-port https.
  defp web_port(scheme, port) when port in [80, 443], do: {:ok, scheme, port}
  defp web_port(_scheme, port), do: {:error, %{kind: :port_refused, port: port}}

  defp resolve_host(host, resolver) do
    case :inet.parse_address(String.to_charlist(host)) do
      {:ok, address} -> {:ok, [address]}
      {:error, _} -> resolve_name(host, resolver)
    end
  end

  defp resolve_name(host, resolver) do
    case resolver.(host) do
      {:ok, [_ | _] = addresses} -> {:ok, addresses}
      _ -> {:error, %{kind: :host_unresolvable, host: host}}
    end
  end

  defp refuse_disallowed(host, addresses) do
    Enum.reduce_while(addresses, :ok, fn address, :ok ->
      case refused_class(address) do
        nil ->
          {:cont, :ok}

        class ->
          {:halt,
           {:error,
            %{
              kind: :address_refused,
              host: host,
              address: to_string(:inet.ntoa(address)),
              class: class
            }}}
      end
    end)
  end

  defp configured_resolver do
    :lagrange_kernel
    |> Lagrange.Config.get_env(__MODULE__, [])
    |> Keyword.get(:resolver, &default_resolver/1)
  end

  # Both families, unioned. A name that answers publicly on one and privately on
  # the other is refused, which a single-family lookup would miss.
  defp default_resolver(host) do
    charlist = String.to_charlist(host)

    addresses =
      Enum.flat_map([:inet, :inet6], fn family ->
        case :inet.getaddrs(charlist, family) do
          {:ok, found} -> found
          {:error, _} -> []
        end
      end)

    case addresses do
      [] -> {:error, :nxdomain}
      found -> {:ok, found}
    end
  end
end
