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

  defmodule Arriving do
    @moduledoc false
    @behaviour Lagrange.Extension

    @impl Lagrange.Extension
    def config_keys,
      do: [
        {:lagrange_kernel, __MODULE__,
         [token: [type: :string, variable: "FR1463_ARRIVING", required_in: [:prod], example: "x"]]}
      ]
  end

  defmodule Sandboxes do
    @moduledoc false
    @behaviour Lagrange.Extension

    @impl Lagrange.Extension
    def config_keys,
      do: [
        {:lagrange_kernel, __MODULE__,
         [key: [type: :string, variable: "SANDBOX_CREDENTIAL_KEY", required_in: [:prod]]]}
      ]
  end

  defmodule Arrived do
    @moduledoc false
    use Lagrange.Product, otp_app: :reelsberry

    identity do
      name("Arrived")
      currency(:usd)
    end

    extensions do
      extension(Lagrange.Product.NamesTest.Registered)
      extension(Lagrange.Product.NamesTest.Arriving)
    end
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

  @placeholder Base.encode64(<<0::384>>)

  @tag subject: "testing/FR-1463/S2"
  test "a new required row arrives in the map" do
    before = Names.example_env(Reelsberry, :prod)
    env = Names.example_env(Arrived, :prod)

    assert env["FR1463_ARRIVING"] == "x"
    refute Map.has_key?(before, "FR1463_ARRIVING")
    assert Map.delete(env, "FR1463_ARRIVING") == before
    assert before["LAGRANGE_TOKEN_SIGNING_SECRET"] == @placeholder
    refute Map.has_key?(before, "REGISTERED_TOKEN")
    refute Map.has_key?(before, "POOL_SIZE")
  end

  @tag subject: "testing/FR-1463/S3"
  test "a row the product does not register is absent" do
    assert Code.ensure_loaded?(Sandboxes)
    refute Map.has_key?(Names.example_env(Reelsberry, :prod), "SANDBOX_CREDENTIAL_KEY")
  end

  @tag subject: "testing/FR-1463/example-is-not-an-option"
  test "example: is a row key, not an option" do
    refute Keyword.has_key?(Names.schema(type: :string, example: "x"), :example)
  end
end
