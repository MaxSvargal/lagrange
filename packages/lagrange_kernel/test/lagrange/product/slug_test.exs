defmodule Lagrange.Product.SlugTest do
  @moduledoc "`platform/FR-083`: the product's name as one lowercase token."
  use ExUnit.Case, async: true

  defp named(name) do
    LagrangeTestKit.Config.with_config(:lagrange_kernel, %{
      :product => Lagrange.Platform.Test.NamedProduct.named(name)
    })

    Lagrange.Config.product_slug()
  end

  @tag scenario: "platform/FR-083/S1"
  test "the slug derives from the product's name" do
    assert named("My Product 2") == "myproduct2"
    assert named("Axonn") == "axonn"
    assert named("Reelsberry") == "reelsberry"
    assert named(" -- ") == "lagrange"
  end

  @tag scenario: "platform/FR-083/S2"
  test "no product leaves the neutral name" do
    LagrangeTestKit.Config.without_config(:lagrange_kernel, [:product, Lagrange.Platform])

    assert Lagrange.Config.product_slug() == "lagrange"
  end

  @tag scenario: "platform/FR-083/S3"
  test "no label under the old name proves anything" do
    refute Code.ensure_loaded?(Lagrange.Accounts.EmailDomainClaim)
    refute Code.ensure_loaded?(Lagrange.Accounts.DomainJoining)
  end
end
