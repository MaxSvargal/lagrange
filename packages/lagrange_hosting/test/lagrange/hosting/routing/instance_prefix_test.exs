defmodule Lagrange.Hosting.Routing.InstancePrefixTest do
  @moduledoc "`deployment/FR-2214/S1`: an instance's reconciler writes its routes under the instance's name."
  use ExUnit.Case, async: true

  import LagrangeTestKit.Config, only: [with_config: 2]
  import LagrangeTestKit.Env, only: [with_env: 1]

  alias Lagrange.Hosting.Routing.CaddyClient

  @moduletag scenario: "deployment/FR-2214/S1"

  defmodule Product do
    @moduledoc false
    use Lagrange.Product, otp_app: :lagrange_hosting

    identity do
      name("FR-2214")
      currency(:usd)
    end

    extensions do
      extension(Lagrange.Hosting.Extension)
    end
  end

  defp instance_setting,
    do: Lagrange.Product.Runtime.config(Product, :test)[:lagrange_hosting][CaddyClient][:instance]

  test "a release started with LAGRANGE_INSTANCE prefixes its routes with the instance" do
    with_env([{"LAGRANGE_INSTANCE", "axonnstage"}])
    assert instance_setting() == "axonnstage"

    with_config(:lagrange_hosting, [{CaddyClient, [instance: instance_setting()]}])

    assert CaddyClient.prefix() == "axonnstage-"
    assert CaddyClient.route_id("stage.axonn.io") == "axonnstage-route-stage-axonn-io"

    assert Enum.all?(
             CaddyClient.route_set([%{hostname: "stage.axonn.io", upstream: "127.0.0.1:4400"}]),
             &String.starts_with?(&1["@id"], "axonnstage-")
           )
  end

  test "a release with no LAGRANGE_INSTANCE keeps the product's slug" do
    with_env([{"LAGRANGE_INSTANCE", nil}])
    assert instance_setting() == nil

    assert CaddyClient.prefix() == Lagrange.Config.product_slug() <> "-"
    assert CaddyClient.route_id("axonn.io") == Lagrange.Config.product_slug() <> "-route-axonn-io"
  end
end
