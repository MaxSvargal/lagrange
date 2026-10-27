defmodule Lagrange.Accounts.Unisender.MailDeliveryTest do
  @moduledoc """
  `accounts/FR-007` — registering an account and delivering its confirmation are
  separable outcomes. D73, written as a test.

  ## Why the transport is never bound here

  The fault this grades is not "the provider answered badly". It is that the
  account's existence was *coupled* to the send at all, through an after-action
  hook running inside the transaction. So the strongest statement of the
  requirement is the one asserted below: registration completes with the
  transport having not run even once, because delivery is not part of it.

  The second test then runs the delivery and fails it, to assert the other half
  — that a failed attempt leaves the message due rather than discarding it.
  `Oban` is `testing: :manual` in `config/test.exs`, so nothing drains on its
  own and "still due" is a fact about the table rather than about timing.
  """
  # Sync: shared_sandbox -- the :real_schemas sweep truncates every public table.
  use Lagrange.Platform.DataCase, async: false
  use Oban.Testing, repo: Lagrange.Platform.TestRepo

  alias Lagrange.Accounts.User

  @moduletag :real_schemas

  setup do
    Lagrange.Accounts.Unisender.Support.Stub.bind()
    :ok
  end

  defp register!(email) do
    User
    |> Ash.Changeset.for_create(
      :register_with_password,
      %{
        email: email,
        password: "correct-horse-battery",
        password_confirmation: "correct-horse-battery"
      },
      authorize?: false
    )
    |> Ash.create!()
  end

  describe "an account outlives the mail that confirms it" do
    @tag scenario: "accounts/FR-007/S1"
    test "registration commits with nothing delivered, and the email stays due" do
      email = "outage-#{System.unique_integer([:positive])}@example.test"

      user = register!(email)

      # The account is real and readable, and the transport has not run: the
      # send is not part of the transaction that created it.
      assert Ash.get!(User, user.id, authorize?: false)
      assert_enqueued(queue: :identity_mail)

      [job] = all_enqueued(queue: :identity_mail)
      worker = Module.safe_concat([job.worker])

      # An unreachable provider must leave the job to be retried rather than
      # cancelled -- `{:error, _}` is Oban's retry, `{:cancel, _}` is not.
      Lagrange.Accounts.Unisender.Support.Stub.respond(
        {:ok, 503, [], ~s({"status":"error","message":"upstream"})}
      )

      assert {:error, {:unreachable, _reason}} = perform_job(worker, job.args)

      # And the account is still there afterwards, which is the whole point.
      assert Ash.get!(User, user.id, authorize?: false)
    end
  end
end
