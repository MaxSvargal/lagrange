defmodule Lagrange.Accounts.InboxTopicTest do
  @moduledoc """
  `accounts/FR-089/S1` and `S2`: a committed inbox write reaches the
  person's topic with the new unread count; a rolled-back one is silent.
  """
  # protects: live views hear only of committed inbox writes
  use Lagrange.Platform.DataCase, async: true

  alias Lagrange.Accounts
  alias Lagrange.Accounts.Binding
  alias Lagrange.Accounts.InboxEntry
  alias Lagrange.Accounts.Notification.InApp
  alias Lagrange.Platform.TestSupport.Generators

  setup do
    tenant = Generators.Tenancy.active_tenant()
    {member, _password} = Generators.Accounts.user()
    Generators.Accounts.membership(member, tenant)
    :ok = InboxEntry.subscribe(tenant.id, member.id)
    %{tenant: tenant, member: member}
  end

  defp notify(ctx, title) do
    InApp.deliver(%{address: ctx.member.id, text: title}, "report failed",
      recipient: %{
        user_id: ctx.member.id,
        tenant_id: ctx.tenant.id,
        subject: :report_failed,
        subject_ref: nil
      },
      title: title
    )
  end

  defp scope(ctx) do
    {:ok, scope} = Binding.bind(ctx.member, ctx.tenant.id)
    scope
  end

  @tag scenario: "accounts/FR-089/S1"
  test "a new entry reaches a live view", ctx do
    assert :ok = notify(ctx, "Report failed")
    assert_receive {:inbox, %{entry: %InboxEntry{} = entry, unread: 1}}
    assert entry.title == "Report failed"

    assert {:ok, _readable} =
             Ash.get(InboxEntry, entry.id, tenant: ctx.tenant.id, authorize?: false)

    assert :ok = notify(ctx, "Report failed again")
    assert_receive {:inbox, %{entry: %InboxEntry{}, unread: 2}}

    assert {:ok, _read} = Accounts.mark_read(entry, scope: scope(ctx))
    assert_receive {:inbox, %{unread: 1} = marked}
    refute Map.has_key?(marked, :entry)

    assert :ok = Accounts.mark_all_read(scope: scope(ctx))
    assert_receive {:inbox, %{unread: 0}}
    refute_received {:inbox, _}
  end

  @tag scenario: "accounts/FR-089/S2"
  test "a rolled-back write is silent", ctx do
    assert {:error, _refused} =
             InboxEntry
             |> Ash.Changeset.for_create(
               :keep,
               %{user_id: ctx.member.id, subject: :report_failed, title: "Report failed"},
               tenant: ctx.tenant.id,
               authorize?: false
             )
             |> Ash.Changeset.after_action(fn _changeset, _entry -> {:error, "refused"} end)
             |> Ash.create()

    refute_receive {:inbox, _}
    assert Ash.read!(InboxEntry, tenant: ctx.tenant.id, authorize?: false) == []
  end
end
