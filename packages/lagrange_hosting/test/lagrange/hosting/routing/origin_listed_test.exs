defmodule Lagrange.Hosting.Routing.OriginListedTest do
  @moduledoc "`platform/FR-334/S4`: hosting's origin check accepts the tenant's listed domains and refuses every other origin."
  use Lagrange.Platform.DataCase, async: true

  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Lagrange.Hosting.Routing.Origin

  @tag subject: "Lagrange.Hosting.Routing.Origin.valid?/1/listed"
  test "a listed domain is accepted and an unlisted origin is refused" do
    with_config(:lagrange_web_kit, domains: ["shop.test", "www.shop.test"])

    assert Origin.valid?(URI.parse("https://www.shop.test"))
    assert Origin.valid?(URI.parse("https://WWW.Shop.Test"))
    refute Origin.valid?(URI.parse("https://other.test"))
  end

  @tag subject: "Lagrange.Hosting.Routing.Origin.valid?/1/unlisted"
  test "with no domains set an origin is refused" do
    refute Origin.valid?(URI.parse("https://www.shop.test"))
  end
end
