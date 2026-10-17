defmodule Axonn.Accounts.BuilderMailHeadersTest do
  @moduledoc """
  `platform/FR-035/S1`: the headers of every notification and invitation mail
  the builder sends are byte-equal to the ones recorded before the identity was
  read from the declaration. From, recipients, reply-to, subject and extra
  headers are compared as literals; the organization cannot be read, so the
  subjects carry the product's name.
  """
  use Axonn.Platform.DataCase, async: true
  use Oban.Testing, repo: Axonn.Platform.TestRepo

  import Swoosh.TestAssertions

  alias Axonn.Accounts.Invitation
  alias Axonn.Accounts.Invitation.Senders.SendInvitationEmail
  alias Axonn.Accounts.Notification.Senders.SendMemberJoinedEmail
  alias Axonn.Accounts.User
  alias Axonn.Build.Senders.SendRunFailureEmail
  alias Axonn.Hosting.Senders.SendEnvironmentStoppedEmail

  @from {"Axonn (test)", "noreply@axonn.test"}
  @project "0b7c35f4-5a3e-4d8e-9a43-6e0f7a0e4b11"

  defp recipient,
    do: %User{id: Ash.UUID.generate(), email: Ash.CiString.new("member@example.test")}

  defp headers(email),
    do: {email.from, email.to, email.cc, email.bcc, email.reply_to, email.subject, email.headers}

  defp sent do
    assert_email_sent(fn email -> send(self(), {:headers, headers(email)}) end)
    assert_received {:headers, headers}
    headers
  end

  test "a run-failure mail" do
    :ok =
      SendRunFailureEmail.deliver(recipient(), %{
        tenant_id: Ash.UUID.generate(),
        project_ref: @project,
        project_name: nil,
        run_ref: Ash.UUID.generate()
      })

    assert sent() ==
             {@from, [{"", "member@example.test"}], [], [], nil, "A run failed in #{@project}",
              %{}}
  end

  test "an environment-stopped mail" do
    :ok =
      SendEnvironmentStoppedEmail.deliver(recipient(), %{
        tenant_id: Ash.UUID.generate(),
        project_ref: @project,
        project_name: "Storefront",
        sandbox_ref: "sbx-1",
        environment_name: nil
      })

    assert sent() ==
             {@from, [{"", "member@example.test"}], [], [], nil,
              "An environment stopped in Storefront", %{}}
  end

  test "a member-joined mail about an organization that cannot be read" do
    :ok =
      SendMemberJoinedEmail.deliver(recipient(), %{
        tenant_id: Ash.UUID.generate(),
        member_email: "new@example.test"
      })

    assert sent() ==
             {@from, [{"", "member@example.test"}], [], [], nil,
              "new@example.test joined an organization on Axonn", %{}}
  end

  test "an invitation to an organization that cannot be read" do
    :ok =
      SendInvitationEmail.deliver(%Invitation{
        id: Ash.UUID.generate(),
        email: Ash.CiString.new("invitee@example.test"),
        tenant_id: Ash.UUID.generate(),
        expires_at: DateTime.add(DateTime.utc_now(), 7, :day)
      })

    for job <- all_enqueued(queue: :identity_mail) do
      assert :ok = perform_job(Module.safe_concat([job.worker]), job.args)
    end

    assert sent() ==
             {@from, [{"", "invitee@example.test"}], [], [], nil,
              "You have been invited to an organization on Axonn", %{}}
  end
end
