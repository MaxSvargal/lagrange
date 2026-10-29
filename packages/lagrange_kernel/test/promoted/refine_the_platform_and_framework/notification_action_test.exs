# Promoted from openspec/changes/refine-the-platform-and-framework/contract/notification_action_test.exs.
# Promoted out of the change at archive; the original stops running with it.

defmodule Lagrange.Promoted.RefineThePlatformAndFramework.NotificationActionTest do
  @moduledoc """
  Promoted out of `refine-the-platform-and-framework` at archive.

  `accounts/FR-042/S1` -- a checkpoint action is a link in the mail.
  """
  # Sync: app_env -- Swoosh's test mailbox is global.
  use ExUnit.Case, async: false

  import Swoosh.Email
  import Swoosh.TestAssertions

  alias Lagrange.Accounts.IdentityUrl
  alias Lagrange.Accounts.Notification.Channel
  alias Lagrange.Accounts.Notification.Mail

  setup :set_swoosh_global

  @label "Review"
  @path "/workspace/studio?run=5b1f0c52-6c19-4a43-8d0e-2a3c8c1f7a10&view=checkpoint"

  describe "accounts/FR-042/S1" do
    @tag subject:
           "Lagrange.Accounts.Notification.Mail/notification-action-a-mail-carrying-the-action-holds-one"
    test "a mail carrying the action holds one link to the checkpoint on the release's host" do
      deliver_with_action()

      assert_email_sent(fn email ->
        links = hrefs(email.html_body)
        url = IdentityUrl.absolute(@path)

        assert Enum.count(links, &(&1 == url)) == 1
        assert email.html_body =~ @label
      end)
    end

    @tag subject:
           "Lagrange.Accounts.Notification.Mail/notification-action-the-link-carries-no-credential-so-following"
    test "the link carries no credential, so following it asks for the person's session" do
      deliver_with_action()

      assert_email_sent(fn email ->
        [link] = Enum.filter(hrefs(email.html_body), &String.contains?(&1, "/workspace/studio"))
        query = link |> URI.parse() |> Map.fetch!(:query) |> URI.decode_query()

        assert Map.keys(query) |> Enum.sort() == ["run", "view"]
      end)
    end

    @tag subject:
           "Lagrange.Accounts.Notification.Mail/notification-action-a-mail-without-an-action-holds-no"
    test "a mail without an action holds no action link" do
      email =
        new()
        |> from(Mail.from_address())
        |> to("person@example.test")
        |> subject("No action")
        |> html_body("<p>Nothing to open.</p>")

      assert :ok = Channel.deliver(email, "mail with no action")

      assert_email_sent(fn email -> assert hrefs(email.html_body) == [] end)
    end
  end

  defp deliver_with_action do
    email =
      new()
      |> from(Mail.from_address())
      |> to("person@example.test")
      |> subject("A checkpoint is waiting")
      |> html_body("<p>A checkpoint is waiting for you.</p>")

    assert :ok =
             Channel.deliver(email, "checkpoint notification",
               action: %{label: @label, path: @path}
             )
  end

  defp hrefs(html) do
    ~r/href="([^"]+)"/ |> Regex.scan(html) |> Enum.map(&List.last/1)
  end
end
