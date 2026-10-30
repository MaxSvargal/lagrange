defmodule Lagrange.Accounts.EventLockTest do
  @moduledoc "Identity events of different subjects insert side by side: the `ash_events` lock is the subject's (`accounts/FR-020`)."
  use Lagrange.Platform.DataCase, async: true

  alias Lagrange.Accounts.PlatformRoles
  alias Lagrange.Platform.TestRepo
  alias Lagrange.Platform.TestSupport.Generators

  @tag subject: "Lagrange.Accounts.Event.LockKey/other-subject-not-held"
  test "a grant waits on no other subject's grant still open in its transaction" do
    {held, _password} = Generators.Accounts.confirmed_user()
    assert {:ok, _granted} = PlatformRoles.set(to_string(held.email), "curator")

    other =
      Task.async(fn ->
        :ok = Ecto.Adapters.SQL.Sandbox.checkout(TestRepo)
        TestRepo.query!("SET LOCAL lock_timeout = '2s'")
        {user, _password} = Generators.Accounts.confirmed_user()
        PlatformRoles.set(to_string(user.email), "curator")
      end)

    assert {:ok, %{platform_role: :curator}} = Task.await(other, 10_000)
  end
end
