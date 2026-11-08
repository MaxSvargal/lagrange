defmodule Lagrange.ConfigProductLoadTest do
  use ExUnit.Case, async: true

  import LagrangeTestKit.Config, only: [with_config: 2]

  @product Lagrange.Resource.Test.ConfigProduct

  setup do
    with_config(:lagrange_kernel, product: @product)
  end

  defp unload do
    :code.purge(@product)
    :code.delete(@product)
    :code.purge(@product)
    refute :erlang.module_loaded(@product)
  end

  @tag scenario: "verification/FR-1164/S1"
  test "an option of a product module nobody loaded yet is read" do
    unload()
    assert Lagrange.Config.product_fact([:identity], :name) == "Config Product"

    unload()
    assert Lagrange.Config.product_name() == "Config Product"
  end
end
