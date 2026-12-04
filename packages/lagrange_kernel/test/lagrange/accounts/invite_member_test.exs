defmodule Lagrange.Accounts.InviteMemberTest do
  @moduledoc "`accounts/FR-078/S2`: a current member is not invited again."
  use Lagrange.Platform.DataCase, async: true

  import Swoosh.TestAssertions

  require Ash.Query

  alias Lagrange.Accounts.Invitation
  alias Lagrange.Accounts.Organization
  alias Lagrange.Platform.TestSupport.Generators

  @tag scenario: "accounts/FR-078/S2"
  test "an address that belongs to a member is refused and nothing is mailed" do
    tenant = Generators.Tenancy.active_tenant()
    {owner, _password} = Generators.Accounts.user()
    Generators.Accounts.membership(owner, tenant)

    address = "member-#{System.unique_integer([:positive])}@example.test"
    {member, _password} = Generators.Accounts.user(email: address)
    Generators.Accounts.membership(member, tenant)

    Oban.drain_queue(queue: :effects)
    Oban.drain_queue(queue: :identity_mail)
    flush_emails()

    {:ok, scope} = Lagrange.Scope.for_tenant(tenant, actor: owner)

    assert {:error, :already_member} =
             Organization.invite_member(scope, "  " <> String.upcase(address))

    assert Invitation
           |> Ash.Query.filter(tenant_id == ^tenant.id)
           |> Ash.read!(authorize?: false) == []

    Oban.drain_queue(queue: :effects)
    Oban.drain_queue(queue: :identity_mail)
    assert_no_email_sent()
  end

  defp flush_emails do
    receive do
      {:email, _email} -> flush_emails()
    after
      0 -> :ok
    end
  end
end
