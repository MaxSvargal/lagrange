defmodule LagrangeTestKit.RowLevelSecurityTest do
  use ExUnit.Case, async: true

  alias LagrangeTestKit.RowLevelSecurity

  @tag subject: "LagrangeTestKit.RowLevelSecurity.enforced/3/refuses-async-test"
  test "an async test is refused before any table is altered" do
    for mode <- [&RowLevelSecurity.enforced/3, &RowLevelSecurity.bypassing/3] do
      assert_raise ArgumentError, ~r/needs async: false/, fn ->
        mode.(KitTest.Repo, ["kit_isolated_rows"], fn -> flunk("ran the body") end)
      end
    end
  end
end
