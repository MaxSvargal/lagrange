defmodule Lagrange.Accounts.InvitationMailEscapeTest do
  @moduledoc "`accounts/FR-081`: the invitation mail shows names as text."
  use Lagrange.Platform.DataCase, async: true
  use Oban.Testing, repo: Lagrange.Platform.TestRepo

  alias Lagrange.Accounts
  alias Lagrange.Accounts.IdentityMail
  alias Lagrange.Accounts.Invitation.Senders.SendInvitationEmail
  alias Lagrange.Platform.TestSupport.Generators

  @tag scenario: "accounts/FR-081/S1"
  test "markup in the organization's and the inviter's names is escaped" do
    tenant = Ash.Seed.update!(Generators.Tenancy.active_tenant(), %{name: "<b>Acme</b>"})
    {inviter, _password} = Generators.Accounts.user()
    Generators.Accounts.membership(inviter, tenant)
    inviter = Ash.Seed.update!(inviter, %{email: "<img src=x>"})

    address = "invited-#{System.unique_integer([:positive])}@example.test"
    invitation = Accounts.invite!(address, tenant.id, %{}, actor: inviter)

    assert :ok = SendInvitationEmail.deliver(invitation)

    assert [job | _] =
             [worker: IdentityMail]
             |> all_enqueued()
             |> Enum.filter(&(&1.args["html"] =~ "/invitations/#{invitation.id}"))

    html = job.args["html"]
    assert html =~ "&lt;b&gt;Acme&lt;/b&gt;"
    assert html =~ "&lt;img src=x&gt;"
    refute html =~ "<b>Acme</b>"
    refute html =~ "<img src=x>"
  end
end
