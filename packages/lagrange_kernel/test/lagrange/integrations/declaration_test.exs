defmodule Lagrange.Integrations.DeclarationTest do
  @moduledoc """
  `platform/FR-289/S2` and `platform/FR-295/S2`: a product offers providers
  by declaration; a stub is neither listed nor usable in production, and an
  adapter that is not a provider fails the product's compile.
  """
  # protects: declared providers, stubs fenced out of production, and the adapter check at compile
  use ExUnit.Case, async: true

  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Lagrange.Integrations
  alias Lagrange.Integrations.Failure

  defmodule NotAProvider do
    @moduledoc false
    def settings_schema, do: []
    def secret_fields, do: []
    def check(_ctx), do: :ok
  end

  defp compile_warnings(source) do
    ExUnit.CaptureIO.capture_io(:stderr, fn ->
      Code.compile_string(source, "fixture_product.ex")
    end)
  end

  defp product(name, integrations) do
    """
    defmodule Lagrange.Integrations.DeclarationTest.#{name} do
      use Lagrange.Product

      identity do
        name("#{name}")
        currency(:usd)
      end

      integrations do
    #{integrations}
      end
    end
    """
  end

  @tag scenario: "platform/FR-289/S2"
  test "a stub is listed and usable in development and test, and neither in production" do
    assert :fake_sms in Enum.map(Integrations.providers(:sms), & &1.name)
    assert {:ok, Lagrange.Integrations.Providers.Stub} = Integrations.adapter(:fake_sms)

    with_config(:lagrange_kernel, release_env: :prod)

    refute :fake_sms in Enum.map(Integrations.providers(:sms), & &1.name)

    assert {:error, %Failure{permanent?: true, reason: reason}} = Integrations.adapter(:fake_sms)
    assert reason =~ ":fake_sms"

    assert {:ok, Lagrange.Platform.TestSupport.PagerGateway} = Integrations.adapter(:pager_gw)
    assert [%{name: :pager_gw}] = Integrations.providers(:pager)
  end

  @tag subject: "Lagrange.Integrations.adapter/1/undeclared-provider"
  test "a provider the product does not declare resolves to no adapter" do
    assert {:error, %Failure{permanent?: true, reason: reason}} = Integrations.adapter(:nowhere)
    assert reason =~ ":nowhere"
  end

  @tag scenario: "platform/FR-295/S2"
  test "an adapter without deliver/2 fails the product's compile, naming the provider" do
    message =
      compile_warnings(
        product(
          "MissingDeliver",
          "    provider(:half, direction: :sms, adapter: #{inspect(NotAProvider)})"
        )
      )

    assert message =~ "provider :half's adapter #{inspect(NotAProvider)} lacks deliver/2"
    assert message =~ "fixture_product.ex"
  end

  @tag subject: "Lagrange.Product.Verifiers.Integrations/undeclared-direction"
  test "a provider naming an undeclared direction, or a direction the platform owns, fails the compile" do
    undeclared =
      compile_warnings(
        product(
          "UndeclaredDirection",
          "    provider(:p, direction: :fax, adapter: Lagrange.Integrations.Providers.Stub)"
        )
      )

    assert undeclared =~ "provider :p names the direction :fax, which is not declared"

    owned =
      compile_warnings(
        product(
          "OwnedDirection",
          "    direction(:sms, adapter: Lagrange.Integrations.Directions.Sms)"
        )
      )

    assert owned =~ "the direction :sms is the platform's own"
  end
end
