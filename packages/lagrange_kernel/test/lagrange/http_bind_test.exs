defmodule Lagrange.HttpBindTest do
  @moduledoc "The endpoint's bind address is a framework row (`platform/FR-228`)."
  use ExUnit.Case, async: true

  import LagrangeTestKit.Config, only: [with_config: 2]
  import LagrangeTestKit.Env, only: [with_env: 1]

  alias Lagrange.Product.Runtime

  defmodule Product do
    @moduledoc false
    use Lagrange.Product, otp_app: :lagrange_kernel

    identity do
      name("FR-228")
      currency(:usd)
    end
  end

  @endpoint Lagrange.Platform.Kernel

  setup do
    with_config(:lagrange_web_kit, endpoint: @endpoint)
    with_env([{"PORT", nil}, {"LAGRANGE_HTTP_BIND", nil}])
  end

  defp http, do: Runtime.config(Product, :dev)[:lagrange_kernel][@endpoint][:http]

  @tag scenario: "platform/FR-228/S1"
  @tag subject: "platform/FR-228/S1/the-bind-address-narrows-the-listener"
  test "LAGRANGE_HTTP_BIND narrows the listener to that address and keeps PORT's port" do
    with_env([{"PORT", "4321"}, {"LAGRANGE_HTTP_BIND", "127.0.0.1"}])
    assert http() == [port: 4321, ip: {127, 0, 0, 1}]

    with_env([{"PORT", nil}])
    assert http() == [ip: {127, 0, 0, 1}]
  end

  @tag subject: "platform/FR-228/S1/an-unset-bind-listens-on-every-address"
  test "an unset bind listens on every address, and an unparsable one refuses to boot" do
    with_env([{"PORT", "4321"}])
    assert http() == [ip: {0, 0, 0, 0, 0, 0, 0, 0}, port: 4321]

    with_env([{"LAGRANGE_HTTP_BIND", "localhost:4000"}])
    assert_raise ArgumentError, ~r/LAGRANGE_HTTP_BIND/, fn -> http() end
  end
end
