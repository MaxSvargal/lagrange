defmodule KitTest.Examples.OwnCountTest do
  use KitTest.DataCase, async: true

  import LagrangeTestKit.Queries

  @tag scenario: "testing/FR-912/S1"
  test "testing/FR-912/S1: a committed row from another test is not counted" do
    committed = "SELECT email FROM kit_counted_rows WHERE NOT (#{written_here()})"
    assert %{rows: [_ | _]} = KitTest.Repo.query!(committed)

    KitTest.Repo.transaction(fn ->
      KitTest.Repo.query!(
        "INSERT INTO kit_counted_rows (email) VALUES ('a@example.com'), ('b@example.com')"
      )

      assert own_count(KitTest.Repo, "kit_counted_rows", "true") == 2
      assert own_count(KitTest.Repo, "kit_counted_rows", "email = 'a@example.com'") == 1
      assert own_count(KitTest.Repo, "kit_counted_rows") == 2
      KitTest.Repo.rollback(:done)
    end)

    assert own_count(KitTest.Repo, "kit_counted_rows") == 0
  end
end
