defmodule LagrangeWeb.Auth.ThrottleAddressLimitTest.FivePerQuarter do
  @moduledoc "A product that takes five sign-in attempts per address in fifteen minutes."
  use Lagrange.Product

  identity do
    name("Five per quarter")
    currency(:usd)
  end

  sign_in do
    address_limit(attempts: 5, minutes: 15)
  end
end

defmodule LagrangeWeb.Auth.ThrottleAddressLimitTest.NoLimit do
  @moduledoc "A product that declares no per-address sign-in limit."
  use Lagrange.Product

  identity do
    name("No limit")
    currency(:usd)
  end
end

defmodule LagrangeWeb.Auth.ThrottleAddressLimitTest do
  @moduledoc "A product declares the per-address sign-in limit (`accounts/FR-082`)."
  # Sync: named_process -- the throttle's counter is one named table.
  use ExUnit.Case, async: false

  import LagrangeTestKit.Config, only: [with_config: 2]
  import Plug.Conn
  import Plug.Test

  alias LagrangeWeb.Auth.Throttle
  alias LagrangeWeb.Auth.Throttle.Source
  alias LagrangeWeb.Auth.ThrottleAddressLimitTest.{FivePerQuarter, NoLimit}

  @secret String.duplicate("a", 64)

  defp address, do: "owner-#{System.unique_integer([:positive])}@example.com"

  defp stranger(n), do: %Source{client: "198.51.100.#{n}"}

  defp remembered_browser(address) do
    session =
      conn(:post, "/")
      |> Map.put(:secret_key_base, @secret)
      |> init_test_session(%{})
      |> Throttle.admitted(address)
      |> get_session()

    Throttle.source(%{address: {192, 0, 2, 7}}, [], session)
  end

  @tag scenario: "accounts/FR-082/S1"
  test "the declared limit holds the sixth client back within fifteen minutes" do
    with_config(:lagrange_kernel, product: FivePerQuarter)
    address = address()

    for n <- 1..5, do: assert(Throttle.sign_in(address, stranger(n)) == :ok)

    assert {:limited, seconds} = Throttle.sign_in(address, stranger(6))
    assert seconds <= 15 * 60
  end

  @tag scenario: "accounts/FR-082/S2"
  test "the owner's browser is tried after strangers used the declared limit up" do
    with_config(:lagrange_kernel, product: FivePerQuarter)
    address = address()
    browser = remembered_browser(address)

    for n <- 1..5, do: Throttle.sign_in(address, stranger(n))
    assert {:limited, _seconds} = Throttle.sign_in(address, stranger(6))

    assert Throttle.sign_in(address, browser) == :ok
  end

  @tag scenario: "accounts/FR-082/S3"
  test "with no declaration the platform's fifty an hour applies" do
    with_config(:lagrange_kernel, product: NoLimit)
    address = address()

    for n <- 1..50 do
      assert Throttle.sign_in(address, %Source{client: "203.0.113.#{n}"}) == :ok,
             "attempt #{n} of the platform's fifty was refused"
    end

    assert {:limited, seconds} = Throttle.sign_in(address, %Source{client: "203.0.113.51"})
    assert seconds <= 60 * 60
  end

  test "a declared window longer than the hour does not compile" do
    assert_raise Spark.Error.DslError, fn ->
      Code.compile_string(
        """
        defmodule LagrangeWeb.Auth.ThrottleAddressLimitTest.TwoHours do
          use Lagrange.Product

          identity do
            name("Two hours")
            currency(:usd)
          end

          sign_in do
            address_limit(attempts: 5, minutes: 120)
          end
        end
        """,
        "address_limit_product.ex"
      )
    end
  end
end
