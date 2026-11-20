defmodule Lagrange.Hosting.Routing.SlotHealthRouteTest do
  @moduledoc "The edge checks a product's slots at the platform's serving path (`deployment/FR-234`)."
  use ExUnit.Case, async: true

  alias Lagrange.Hosting.Routing.CaddyClient

  @tag subject: "deployment/FR-234/S1"
  test "the slot route asks /_lagrange/serving and never the old path" do
    placed =
      CaddyClient.place(%{}, [%{hostname: "a.example.com", upstream: "10.0.0.1:4000"}],
        platform_upstreams: ["127.0.0.1:4000", "127.0.0.1:4001"]
      )

    [%{"handle" => [proxy]}] = placed["errors"]["routes"]

    assert proxy["health_checks"]["active"]["uri"] == "/_lagrange/serving"
    refute inspect(placed) =~ "/_axonn/serving"
  end
end
