defmodule KitTest.Examples.SharesTest do
  use ExUnit.Case, async: true
  use AxonnTestKit.Shares

  @moduletag shares: [:kit_port]

  test "the module holds its claim while its tests run" do
    assert AxonnTestKit.Shares.free() == %{kit_port: 0}
  end
end
