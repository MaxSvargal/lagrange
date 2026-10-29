defmodule Lagrange.Platform.Promoted.GrantAskedHostsAndHoldBackGuessing.ResetAnswerTest do
  @moduledoc """
  Promoted out of the archived change grant-asked-hosts-and-hold-back-guessing.

  `accounts/FR-036/S3`: a reset request for a registered address is answered
  as one for an unregistered address is, and its mail is queued, so the
  answer tells nothing about the account or the provider.
  """
  use Lagrange.Platform.DataCase, async: true
  use Oban.Testing, repo: Lagrange.Platform.TestRepo

  alias Lagrange.Accounts.PasswordReset
  alias Lagrange.Platform.TestSupport.Generators

  describe "accounts/FR-036/S3" do
    @describetag scenario: "accounts/FR-036/S3"
    test "a registered address is answered as an unregistered one, and queued" do
      {user, _password} = Generators.Accounts.user()
      unknown = "nobody-#{System.unique_integer([:positive])}@example.test"

      assert PasswordReset.request(to_string(user.email)) == PasswordReset.request(unknown)

      assert [_queued] =
               all_enqueued(worker: PasswordReset, args: %{"email" => to_string(user.email)})
    end
  end
end
