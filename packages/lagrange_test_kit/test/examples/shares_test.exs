defmodule KitTest.Examples.SharesTest do
  use ExUnit.Case, async: true
  use LagrangeTestKit.Shares

  @moduletag shares: [:kit_port]

  test "the module holds its claim while its tests run" do
    assert LagrangeTestKit.Shares.free() == %{kit_port: 0}
  end
end
