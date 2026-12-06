defmodule KitTest.Examples.OwnCountTest do
  # Sync: shared_sandbox -- the test commits a row to a shared table, which no other test may count.
  use KitTest.DataCase,
    async: false,
    reason: "commits a row to a shared table, which no other test may count"

  import LagrangeTestKit.Queries

  @moduletag :committing

  @committed "committed-elsewhere@example.com"

  @tag scenario: "testing/FR-912/S1"
  test "testing/FR-912/S1: a committed row from another test is not counted" do
    KitTest.Repo.query!("INSERT INTO kit_subscribers (email) VALUES ($1)", [@committed])

    try do
      KitTest.Repo.transaction(fn ->
        KitTest.Repo.query!(
          "INSERT INTO kit_subscribers (email) VALUES ('a@example.com'), ('b@example.com')"
        )

        assert own_count(KitTest.Repo, "kit_subscribers", "true") == 2
        assert own_count(KitTest.Repo, "kit_subscribers", "email = 'a@example.com'") == 1
        assert own_count(KitTest.Repo, "kit_subscribers") == 2
        KitTest.Repo.rollback(:done)
      end)

      assert own_count(KitTest.Repo, "kit_subscribers") == 0
    after
      KitTest.Repo.query!("DELETE FROM kit_subscribers WHERE email = $1", [@committed])
    end
  end
end
