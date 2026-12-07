defmodule Lagrange.Hosting.Routing.CaddyRouteSetTest do
  @moduledoc """
  The shape of the route set a reconcile pass writes (`routing/FR-049`):
  top-level routes, one per hostname and a crawler route ahead of it where
  the hostname has a crawler file. What the proxy routes after
  the write is graded by the contract's fake admin; this pins the objects.
  """
  use ExUnit.Case, async: true
  use ExUnitProperties

  alias Lagrange.Hosting.Routing.CaddyClient

  @routes [
    %{hostname: "b.example.com", upstream: "10.0.0.2:4000"},
    %{hostname: "a.example.com", upstream: "10.0.0.1:4000", crawler_file: "User-agent: *\n"},
    %{hostname: "c.example.com", upstream: nil, crawler_file: "Disallow: /\n"}
  ]

  @tag subject: "Lagrange.Hosting.Routing.CaddyClient/route-config-4-s-objects-their-route"
  test "route_config/4's objects with their route_id/1, in hostname order" do
    [b, %{crawler_file: a_crawler} = a, %{crawler_file: c_crawler} = c] = @routes
    a_id = CaddyClient.route_id(a.hostname)

    expected = [
      # A crawler file beside an upstream is its own route, ahead of the
      # proxy's: Caddy 2.11.4 labels a request with its route's first
      # handler, so a leg inside the proxy's route would count as activity.
      CaddyClient.route_config(a_id <> "-crawler", a.hostname, nil, a_crawler),
      CaddyClient.route_config(a_id, a.hostname, a.upstream),
      CaddyClient.route_config(CaddyClient.route_id(b.hostname), b.hostname, b.upstream),
      CaddyClient.route_config(CaddyClient.route_id(c.hostname), c.hostname, nil, c_crawler)
    ]

    assert CaddyClient.route_set(@routes) == expected
  end

  @tag subject: "Lagrange.Hosting.Routing.CaddyClient/each-hostname-s-own-top-level-host"
  test "each hostname's own top-level host matcher, so per-host metrics name it" do
    # Measured on Caddy 2.11.4: a host named only inside a subroute is
    # counted as `host="_other"`, which would hide every app's activity.
    hosts =
      for route <- CaddyClient.route_set(@routes) do
        assert [%{"host" => [host]} | _] = route["match"]
        host
      end

    assert hosts == ["a.example.com", "a.example.com", "b.example.com", "c.example.com"]
  end

  @tag subject: "Lagrange.Hosting.Routing.CaddyClient/every-id-distinct-so-caddy-never-rejects"
  test "every @id is distinct, so Caddy never rejects the write" do
    routes = [
      %{hostname: "a.b.example", upstream: "10.0.0.1:4000"},
      %{hostname: "a-b.example", upstream: "10.0.0.2:4000"},
      %{hostname: "a.b.example", upstream: "10.0.0.3:4000"}
    ]

    set = CaddyClient.route_set(routes)
    ids = Enum.map(set, & &1["@id"])

    assert length(set) == 2, "one route per hostname, the first kept"
    assert ids == Enum.uniq(ids)
    assert Enum.all?(ids, &String.starts_with?(&1, CaddyClient.prefix() <> "route-"))
    assert [_a_b, a_dot_b] = set
    assert inspect(a_dot_b) =~ "10.0.0.1:4000"
  end

  describe "deployment/FR-237/S1" do
    @describetag scenario: "deployment/FR-237/S1/caddy-namespace"

    defp outside do
      gen all(
            name <- string(:alphanumeric, min_length: 1, max_length: 8),
            id <-
              member_of([
                nil,
                "host-" <> name,
                "shop-" <> name,
                "x" <> CaddyClient.prefix() <> name
              ])
          ) do
        route = %{"match" => [%{"host" => [name <> ".example"]}], "terminal" => true}
        if id, do: Map.put(route, "@id", id), else: route
      end
    end

    defp inside do
      gen all(name <- string(:alphanumeric, min_length: 1, max_length: 8)) do
        %{"@id" => CaddyClient.prefix() <> name, "handle" => [%{"handler" => "static_response"}]}
      end
    end

    defp tagged(gen, tag), do: map(gen, &{tag, &1})

    @tag subject: "deployment/FR-237/S1/caddy-namespace"
    property "a write keeps every route and error route outside the namespace, in order" do
      check all(
              routes <- list_of(one_of([tagged(outside(), :out), tagged(inside(), :in)])),
              errors <- list_of(one_of([tagged(outside(), :out), tagged(inside(), :in)])),
              written <- list_of(member_of(@routes), max_length: 3)
            ) do
        kept = for {:out, route} <- routes, do: route
        kept_errors = for {:out, route} <- errors, do: route

        config = %{
          "listen" => [":443"],
          "routes" => Enum.map(routes, &elem(&1, 1)),
          "errors" => %{"routes" => Enum.map(errors, &elem(&1, 1))}
        }

        placed = CaddyClient.place(config, written, platform_upstreams: ["127.0.0.1:4000"])
        {ours, theirs} = Enum.split(placed["routes"], length(placed["routes"]) - length(kept))

        assert theirs == kept
        assert ours == CaddyClient.route_set(written)
        assert Enum.all?(ours, &String.starts_with?(&1["@id"], CaddyClient.prefix()))
        assert Enum.reject(placed["errors"]["routes"], &inside?/1) == kept_errors
        assert placed["listen"] == [":443"]
      end
    end

    defp inside?(%{"@id" => id}), do: String.starts_with?(id, CaddyClient.prefix())
    defp inside?(_route), do: false
  end

  @tag subject: "Lagrange.Hosting.Routing.CaddyClient/empty-source-empty-set"
  test "an empty source is an empty set" do
    assert CaddyClient.route_set([]) == []
  end

  @tag scenario: "routing/FR-060/S4"
  test "the same routes read in another order place the same config" do
    config = %{"listen" => [":443"]}
    opts = [platform_upstreams: ["10.0.0.9:4000"]]

    assert CaddyClient.place(config, Enum.reverse(@routes), opts) ==
             CaddyClient.place(config, @routes, opts)
  end
end
