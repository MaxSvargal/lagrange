defmodule Lagrange.Resource.InvariantsReconcileTest do
  @moduledoc "`platform/FR-219`: a reconciliation finds what the transaction missed."
  use Lagrange.Resource.Test.DataCase, async: true

  alias Lagrange.Resource.Invariants.{Issue, Reconcile}
  alias Lagrange.Resource.Test.InvariantFixtures.{Grant, ScannedGrant, SettledGrant, Sink}

  setup do
    LagrangeTestKit.Config.with_config(:lagrange_resource, %{
      Lagrange.Resource.Invariants => [sink: Sink]
    })
  end

  @tag scenario: "platform/FR-219/S1"
  @tag subject: "platform/FR-219/S1/a-row-broken-by-a-direct-write-is-named-and"
  test "a row broken by a direct write is named, and a second run hands the same key again" do
    grant(SettledGrant, "a", 5)
    broken = grant(SettledGrant, "a", 5)
    write(broken, -5)
    other = grant(SettledGrant, "b", -5)

    assert [%Issue{} = issue] = reconcile(SettledGrant, "a")
    assert issue.invariant == "#{inspect(SettledGrant)}.settled"
    assert {issue.key, issue.tenant} == {broken.id, "a"}
    assert issue.values == %{"credits_left" => -5}
    assert {issue.action, issue.actor} == {nil, nil}

    Ash.Seed.seed!(SettledGrant, %{tenant_id: "a", credits_left: 1}, tenant: "a")
    assert [again] = reconcile(SettledGrant, "a")
    assert {again.invariant, again.key} == {issue.invariant, issue.key}

    assert [%Issue{key: key}] = reconcile(SettledGrant, "b")
    assert key == other.id
  end

  @tag scenario: "platform/FR-219/S1"
  @tag subject: "platform/FR-219/S1/an-invariant-that-is-off-for-the-tenant-is"
  test "an invariant that is off for the tenant is not read" do
    grant(SettledGrant, "c", -5)
    assert reconcile(SettledGrant, "c") == []
  end

  @tag scenario: "platform/FR-219/S1"
  @tag subject: "platform/FR-219/S1/each-invariant-of-a-resource-is-read-and-no"
  test "each invariant of a resource is read, and no tenant reads no tenant's rows" do
    grant = grant(Grant, "a", -5)

    assert Enum.sort(Enum.map(reconcile(Grant, "a"), &{&1.invariant, &1.key})) == [
             {"#{inspect(Grant)}.never_overdrawn", grant.id},
             {"#{inspect(Grant)}.payer_never_overdrawn", grant.id}
           ]

    assert reconcile(Grant, nil) == []
  end

  @tag scenario: "platform/FR-219/S1"
  @tag subject: "platform/FR-219/S1/a-scan-s-positions-are-handed-over-beside"
  test "a scan's positions are handed over beside the rows, for the one tenant a column names" do
    below = grant(ScannedGrant, "a", -1)
    seven = grant(ScannedGrant, "a", 7)
    grant(ScannedGrant, "b", -2)

    assert [{below.id, %{"credits_left" => -1}}, {seven.id, %{"position" => 7}}] ==
             Enum.map(reconcile(ScannedGrant, "a"), &{&1.key, &1.values})
  end

  @tag scenario: "platform/FR-127/S1"
  @tag subject: "platform/FR-127/S1/a-scan-refuses-a-touched-row-in-the-transaction"
  test "a scan refuses a touched row in the transaction" do
    grant(ScannedGrant, "a", 7)
    grant = grant(ScannedGrant, "a", 5)

    assert {:error, %Ash.Error.Invalid{} = error} = Ash.update(grant, %{credits_left: 7})
    assert Exception.message(error) =~ "Seven is not a balance."
    assert {:ok, _grant} = Ash.update(grant, %{credits_left: 6})
  end

  defp grant(resource, tenant, credits),
    do: Ash.Seed.seed!(resource, %{tenant_id: tenant, credits_left: credits}, tenant: tenant)

  defp write(grant, credits) do
    Lagrange.Resource.TestRepo.query!(
      "UPDATE invariant_grants SET credits_left = $1 WHERE id = $2",
      [credits, Ecto.UUID.dump!(grant.id)]
    )
  end

  defp reconcile(resource, tenant) do
    :ok = Reconcile.run(resource, tenant)
    issues([])
  end

  defp issues(found) do
    receive do
      {:issue, issue} -> issues([issue | found])
    after
      0 -> Enum.reverse(found)
    end
  end
end
