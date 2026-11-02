defmodule Lagrange.Engine.ProductDefinitionTest do
  # Sync: app_env -- the product definition and the engine's config are global app env.
  use ExUnit.Case, async: false

  defmodule Pipelines do
    use Lagrange.Engine.Registry,
      pipelines: []
  end

  defmodule Product do
    use Lagrange.Product

    identity do
      name("Declares pipelines")
      currency(:usd)
    end

    engine do
      pipelines(Lagrange.Engine.ProductDefinitionTest.Pipelines)
    end
  end

  @tag scenario: "platform/FR-102/S1"
  test "the engine reads the pipelines module its product declares" do
    LagrangeTestKit.Config.with_config(:lagrange_kernel, %{product: Product})
    LagrangeTestKit.Config.without_config(:lagrange_engine, [Lagrange.Engine])
    assert Lagrange.Engine.Config.pipelines() == Pipelines
  end

  @tag scenario: "platform/FR-102/S1"
  @tag subject: "platform/FR-102/S1/key-wins"
  test "a suite's key replaces the declaration" do
    LagrangeTestKit.Config.with_config(:lagrange_kernel, %{product: Product})

    LagrangeTestKit.Config.with_config(:lagrange_engine, %{
      Lagrange.Engine => [pipelines: Lagrange.Engine.Registry.Empty]
    })

    assert Lagrange.Engine.Config.pipelines() == Lagrange.Engine.Registry.Empty
  end
end
