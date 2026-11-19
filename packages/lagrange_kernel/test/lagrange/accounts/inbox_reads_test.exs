defmodule Lagrange.Accounts.InboxReadsTest do
  @moduledoc """
  `accounts/FR-088/S1` to `S3`: a person lists, counts and marks only their
  own inbox entries, in the organization they are bound to.
  """
  # protects: an inbox reached only by its owner, one organization at a time
  use Lagrange.Platform.DataCase, async: true

  alias Lagrange.Accounts
  alias Lagrange.Accounts.Binding
  alias Lagrange.Accounts.InboxEntry
  alias Lagrange.Platform.TestSupport.Generators

  setup do
    tenant = Generators.Tenancy.active_tenant()
    {member, _password} = Generators.Accounts.user()
    Generators.Accounts.membership(member, tenant)
    %{tenant: tenant, member: member}
  end

  defp keep(user, tenant, title) do
    InboxEntry
    |> Ash.Changeset.for_create(
      :keep,
      %{user_id: user.id, subject: :report_failed, title: title},
      tenant: tenant.id,
      authorize?: false
    )
    |> Ash.create!()
  end

  defp stored(tenant), do: Ash.read!(InboxEntry, tenant: tenant.id, authorize?: false)

  # The person bound to the organization, as a session is.
  defp scope(user, tenant) do
    {:ok, scope} = Binding.bind(user, tenant.id)
    scope
  end

  @tag scenario: "accounts/FR-088/S1"
  test "marking all read clears the count", %{tenant: tenant, member: member} do
    for title <- ["First", "Second", "Third"], do: keep(member, tenant, title)

    assert {:ok, 3} = Accounts.unread_count(scope: scope(member, tenant))
    assert {:ok, listed} = Accounts.inbox(scope: scope(member, tenant))
    assert Enum.map(listed.results, & &1.title) == ["Third", "Second", "First"]

    assert :ok = Accounts.mark_all_read(scope: scope(member, tenant))

    assert {:ok, 0} = Accounts.unread_count(scope: scope(member, tenant))
    assert entries = stored(tenant)
    assert length(entries) == 3
    assert Enum.all?(entries, & &1.read_at)
  end

  @tag scenario: "accounts/FR-088/S2"
  test "another person's entry is out of reach", %{tenant: tenant, member: member} do
    {other, _password} = Generators.Accounts.user()
    Generators.Accounts.membership(other, tenant)
    entry = keep(member, tenant, "Report failed")

    assert {:ok, listed} = Accounts.inbox(scope: scope(other, tenant))
    assert listed.results == []
    assert {:ok, 0} = Accounts.unread_count(scope: scope(other, tenant))

    assert {:error, %Ash.Error.Forbidden{}} =
             Accounts.mark_read(entry, scope: scope(other, tenant))

    assert :ok = Accounts.mark_all_read(scope: scope(other, tenant))
    assert [%{read_at: nil}] = stored(tenant)
    assert {:ok, 1} = Accounts.unread_count(scope: scope(member, tenant))

    assert {:ok, %{read_at: %DateTime{}}} =
             Accounts.mark_read(entry, scope: scope(member, tenant))

    assert {:ok, 0} = Accounts.unread_count(scope: scope(member, tenant))
  end

  @tag scenario: "accounts/FR-088/S3"
  test "another organization's entries stay there", %{tenant: first, member: member} do
    second = Generators.Tenancy.active_tenant()
    Generators.Accounts.membership(member, second)
    keep(member, first, "In the first")

    assert {:ok, listed} = Accounts.inbox(scope: scope(member, second))
    assert listed.results == []
    assert {:ok, 0} = Accounts.unread_count(scope: scope(member, second))
    assert {:ok, 1} = Accounts.unread_count(scope: scope(member, first))
  end
end
