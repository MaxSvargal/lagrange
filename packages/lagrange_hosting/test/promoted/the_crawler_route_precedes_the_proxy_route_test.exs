defmodule Lagrange.Hosting.Promoted.TheCrawlerRoutePrecedesTheProxyRouteTest do
  @moduledoc """
  Promoted out of the archived change named in the header.

  `routing/FR-035/S1`: a hostname holding a crawler file and a running sandbox is two
  routes in the one route set the platform writes, the crawler leg first and
  the proxy route immediately after it, each with an id of its own.

  Graded through `Lagrange.Hosting.Routing.CaddyClient.route_set/1`, the list
  `replace_routes/1` writes whole. For every generated set of registrations:

    * the crawler route matches the hostname and the crawler path only and
      answers from the stored text, with no upstream;
    * the next route is that hostname's proxy route;
    * no route for that hostname that dials an upstream comes before it, so
      the leg is never shadowed;
    * no route nests the crawler leg inside another handler, since the proxy
      attributes a request's activity to its route's first handler;
    * every id is distinct, or the proxy refuses the whole write.

  `Axonn.Routing.CaddyMetricsShapeTest` grades the outcome on a real proxy;
  this grades the placement on every input shape.
  """
  use ExUnit.Case, async: true
  use ExUnitProperties

  alias Lagrange.Hosting.Routing.CaddyClient

  @tag subject: "Lagrange.Hosting.Routing.CaddyClient/each-crawler-route-sits-immediately"
  property "each crawler route sits immediately ahead of its hostname's proxy route" do
    check all(routes <- registrations(), max_runs: 200) do
      set = CaddyClient.route_set(routes)
      ids = Enum.map(set, & &1["@id"])

      assert ids == Enum.uniq(ids), "two routes share an id: #{inspect(ids)}"

      refute Enum.any?(set, &nested?/1),
             "a route nests a leg inside another handler: #{inspect(set)}"

      for %{hostname: host, upstream: up, crawler_file: file} <- first_per_host(routes),
          is_binary(up) and is_binary(file) do
        index = Enum.find_index(set, &crawler_route?(&1, host))
        assert index, "no crawler route for #{host} in #{inspect(set)}"

        crawler = Enum.at(set, index)
        assert [%{"handler" => "static_response", "body" => ^file}] = crawler["handle"]

        assert proxy_route?(Enum.at(set, index + 1), host, up),
               "the route after #{host}'s crawler route is not its proxy route"

        refute set |> Enum.take(index) |> Enum.any?(&dials_for?(&1, host)),
               "a route dialling an upstream for #{host} comes before its crawler route"
      end
    end
  end

  defp registrations do
    label = StreamData.string(Enum.concat(?a..?e, ?0..?1), min_length: 1, max_length: 3)
    upstream = StreamData.member_of([nil, "10.0.0.1:4000", "10.0.0.2:4000"])
    file = StreamData.member_of([nil, "User-agent: *\nDisallow: /\n", ""])

    StreamData.fixed_map(%{
      hostname: StreamData.map(label, &(&1 <> ".example.com")),
      upstream: upstream,
      crawler_file: file
    })
    |> StreamData.filter(&(is_binary(&1.upstream) or is_binary(&1.crawler_file)))
    |> StreamData.list_of(max_length: 8)
  end

  defp first_per_host(routes), do: Enum.uniq_by(routes, & &1.hostname)

  defp crawler_route?(route, host),
    do: route["match"] == [%{"host" => [host], "path" => [CaddyClient.crawler_path()]}]

  defp proxy_route?(nil, _host, _up), do: false

  defp proxy_route?(route, host, up) do
    route["match"] == [%{"host" => [host]}] and
      match?(
        [%{"handler" => "reverse_proxy", "upstreams" => [%{"dial" => ^up}]}],
        route["handle"]
      )
  end

  defp dials_for?(route, host) do
    [%{"host" => hosts} | _] = route["match"]
    host in hosts and Enum.any?(route["handle"], &(&1["handler"] == "reverse_proxy"))
  end

  defp nested?(route), do: Enum.any?(route["handle"], &Map.has_key?(&1, "routes"))
end
