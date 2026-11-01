defmodule Lagrange.Product.NamesTest do
  @moduledoc "One table names what a product connects with (`platform/FR-084`)."
  use ExUnit.Case, async: true

  alias Lagrange.Product.Names

  defmodule Reelsberry do
    @moduledoc false
    use Lagrange.Product, otp_app: :reelsberry

    identity do
      name("Reelsberry")
      currency(:usd)
    end

    extensions do
      extension(Lagrange.Product.NamesTest.Registered)
    end
  end

  defmodule Registered do
    @moduledoc false
    @behaviour Lagrange.Extension

    @impl Lagrange.Extension
    def config_keys,
      do: [{:lagrange_kernel, __MODULE__, [token: [type: :string, variable: "REGISTERED_TOKEN"]]}]
  end

  defmodule Unregistered do
    @moduledoc false
    @behaviour Lagrange.Extension

    @impl Lagrange.Extension
    def config_keys,
      do: [{:lagrange_kernel, __MODULE__, [token: [type: :string, variable: "UNREGISTERED"]]}]
  end

  defmodule Shop do
    @moduledoc false
    use Lagrange.Product, otp_app: :shop

    identity do
      name("Shop")
      currency(:usd)
    end

    names do
      role("shop_owner")
    end
  end

  describe "platform/FR-084/S1" do
    @describetag scenario: "platform/FR-084/S1"

    @tag subject: "platform/FR-084/S1"
    test "names derive from the app, and rows come only from registered extensions" do
      table = Names.table(Reelsberry)

      assert table.app == :reelsberry
      assert table.role == "reelsberry_app"
      assert table.test_database == "reelsberry_test"
      assert table.database == "reelsberry_prod"

      variables = Enum.map(table.rows, & &1.variable)
      assert "REGISTERED_TOKEN" in variables
      assert "LAGRANGE_BASE_URL" in variables
      refute "UNREGISTERED" in variables
    end
  end

  describe "platform/FR-084/S2" do
    @describetag scenario: "platform/FR-084/S2"

    @tag subject: "platform/FR-084/S2"
    test "a declared role replaces the derived one and leaves the others derived" do
      assert %{role: "shop_owner", test_database: "shop_test"} = Names.table(Shop)
    end
  end
end
