defmodule Lagrange.Promoted.ShareOneTunedTestDatabase.TunedSettingsTest do
  @moduledoc "`testing/FR-019`: the server a test run starts is tuned for tests."
  use KitTest.DataCase, async: true

  @tag scenario: "testing/FR-019/S1"
  test "a test sees fsync, synchronous_commit and full_page_writes off" do
    for setting <- ["fsync", "synchronous_commit", "full_page_writes"] do
      assert %{rows: [["off"]]} = Ecto.Adapters.SQL.query!(KitTest.Repo, "SHOW #{setting}"),
             setting
    end
  end
end
