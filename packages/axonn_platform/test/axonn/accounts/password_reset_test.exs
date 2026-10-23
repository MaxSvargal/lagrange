defmodule Axonn.Accounts.PasswordResetTest do
  @moduledoc """
  `Axonn.Accounts.PasswordReset` answers every address the same and only its
  job tells registered from unknown ones.
  """
  use Axonn.Platform.DataCase, async: true
  use Oban.Testing, repo: Axonn.Platform.TestRepo
  # guards: BUG-038, the reset answer told registered addresses from unknown ones

  alias Axonn.Accounts.IdentityMail
  alias Axonn.Accounts.PasswordReset
  alias Axonn.Platform.TestSupport.Generators

  defp perform_queued do
    for job <- all_enqueued(worker: PasswordReset), do: perform_job(PasswordReset, job.args)
  end

  @tag subject: "Axonn.Accounts.PasswordReset/unregistered-address-reported-such"
  test "🔒 an unregistered address gets the same answer and no mail" do
    assert :ok =
             PasswordReset.request("nobody-#{System.unique_integer([:positive])}@example.test")

    assert [{:cancel, :no_account}] = perform_queued()
    assert [] = all_enqueued(worker: IdentityMail)
  end

  @tag subject: "Axonn.Accounts.PasswordReset/blank-address-lookup"
  test "🔒 a blank address is not a lookup" do
    assert :ok = PasswordReset.request("   ")
    assert [] = all_enqueued(worker: PasswordReset)
  end

  @tag subject: "Axonn.Accounts.PasswordReset/registered-address-sent-reset-link"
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
    assert job.args["subject"] == "Сброс пароля"
    assert job.args["html"] =~ "/password-reset/"
  end
end
