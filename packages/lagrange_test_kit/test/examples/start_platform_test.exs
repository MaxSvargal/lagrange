defmodule KitTest.Examples.StartPlatformTest do
  @moduledoc """
  A product's `test/test_helper.exs` is the one call, and its `test` alias passes
  `--no-start`:

      LagrangeTestKit.start_platform(product: MyApp.Product)

  The kit reaches the kernel at run time, so a suite with no kernel fails naming it.
  """
  use ExUnit.Case, async: true

  test "the call reaches the kernel through the suite entry" do
    error =
      assert_raise UndefinedFunctionError, fn ->
        LagrangeTestKit.start_platform(product: KitTest.Product, migrations: [])
      end

    assert error.module == Lagrange.Platform.Suite
    assert error.function == :prepare
  end
end
