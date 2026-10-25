defmodule KitTest.Examples.CommittingTenantTest do
  use KitTest.DataCase, async: true

  @moduletag :committing

  test "a committing test's rows are deleted by key with its tenant" do
    tenant = AxonnTestKit.Database.committing_tenant(KitTest.Repo)
    row = KitTest.Repo.insert!(%KitTest.Subscriber{email: "committed@example.com"})
    AxonnTestKit.Database.committed(tenant, "kit_subscribers", row.id)

    AxonnTestKit.Database.delete_tenant!(KitTest.Repo, tenant)
    refute KitTest.Repo.get(KitTest.Subscriber, row.id)
  end
end
