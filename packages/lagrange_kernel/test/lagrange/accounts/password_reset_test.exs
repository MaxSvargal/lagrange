defmodule Lagrange.Accounts.PasswordResetTest do
  @moduledoc """
  `Lagrange.Accounts.PasswordReset` answers every address the same and only its
  job tells registered from unknown ones.
  """
  use Lagrange.Platform.DataCase, async: true
  use Oban.Testing, repo: Lagrange.Platform.TestRepo
  # guards: BUG-038, the reset answer told registered addresses from unknown ones

  alias Lagrange.Accounts.IdentityMail
  alias Lagrange.Accounts.PasswordReset
  alias Lagrange.Platform.TestSupport.Generators

  defp perform_queued do
    for job <- all_enqueued(worker: PasswordReset), do: perform_job(PasswordReset, job.args)
  end

  @tag scenario: "accounts/FR-079/S1"
  @tag subject: "Lagrange.Accounts.PasswordReset/unregistered-address-reported-such"
  test "🔒 an unregistered address gets the same answer and no mail" do
    assert :ok =
             PasswordReset.request("nobody-#{System.unique_integer([:positive])}@example.test")

    assert [{:cancel, :no_account}] = perform_queued()
    assert [] = all_enqueued(worker: IdentityMail)
  end

  @tag subject: "Lagrange.Accounts.PasswordReset/blank-address-lookup"
  test "🔒 a blank address is not a lookup" do
    assert :ok = PasswordReset.request("   ")
    assert [] = all_enqueued(worker: PasswordReset)
  end

  @tag scenario: "accounts/FR-079/S2"
  @tag subject: "Lagrange.Accounts.PasswordReset/registered-address-sent-reset-link"
  test "🔒 a registered address is queued the reset link in the account's language" do
    {user, _password} = Generators.Accounts.user()
    user = Ash.Seed.update!(user, %{locale: :ru})

    assert :ok = PasswordReset.request(to_string(user.email), :en)
    assert [:ok] = perform_queued()

    assert [job] =
             [worker: IdentityMail]
             |> all_enqueued()
             |> Enum.filter(&(&1.args["html"] =~ "/password-reset/"))

    assert job.args["to"] == [to_string(user.email)]
    assert job.args["language"] == "ru"
    # "Password reset" in Russian
    assert job.args["subject"] ==
             "\u{0421}\u{0431}\u{0440}\u{043E}\u{0441} \u{043F}\u{0430}\u{0440}\u{043E}\u{043B}\u{044F}"

    assert job.args["html"] =~ "/password-reset/"
  end
end
