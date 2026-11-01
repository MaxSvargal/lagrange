defmodule KitTest.Examples.CommittingTenantTest do
  # Sync: shared_sandbox -- commits past the sandbox, so a reader across tenants sees its rows
  use KitTest.DataCase, async: false

  @moduletag :committing

  test "a committing test's rows are deleted by key with its tenant" do
    tenant = LagrangeTestKit.Database.committing_tenant(KitTest.Repo)
    row = KitTest.Repo.insert!(%KitTest.Subscriber{email: "committed@example.com"})
    LagrangeTestKit.Database.committed(tenant, "kit_subscribers", row.id)

    LagrangeTestKit.Database.delete_tenant!(KitTest.Repo, tenant)
    refute KitTest.Repo.get(KitTest.Subscriber, row.id)
  end
end
