defmodule Lagrange.Accounts.UserPolicyTest do
  @moduledoc """
  Who may read a user.

  ## Why this file exists even though nothing was failing

  `Ash.Policy.Authorizer` was already on `Lagrange.Accounts.User` when T012 began,
  carrying only the authentication bypass — so every read outside an
  authentication interaction was already refused, and T012 added *permission*
  rather than prohibition. A change of that shape has no failing test to make
  pass, and the honest substitute is a test that states the resulting rule in
  both directions.

  ⚠️ Both directions, because each half alone is satisfied by a defect: no read
  policy passes every "cannot read someone else" assertion, and
  `authorize_if always()` passes every "can read myself" one.

  ## What is deliberately not asserted here

  "Members of a shared organization may see each other." That rule needs
  `Lagrange.Accounts.Membership`, which T018 creates. Writing it now would mean
  guessing at a relationship that does not exist, and a guessed policy is worse
  than an absent one — it looks decided.
  """
  use Lagrange.Platform.DataCase, async: true
  # guards: unstated -- a user reads only their own user record, and an operator reads every user

  alias Lagrange.Accounts.User
  alias Lagrange.Platform.TestSupport.Generators

  defp read_users(actor) do
    User
    |> Ash.Query.for_read(:read, %{}, actor: actor)
    |> Ash.read()
  end

  @tag subject: "Lagrange.Accounts.User/user-read-themselves"
  test "a user can read themselves" do
    {user, _password} = Generators.Accounts.user()

    assert {:ok, results} = read_users(user)
    assert Enum.map(results, & &1.id) == [user.id]
  end

  @tag subject: "Lagrange.Accounts.User/user-read-anyone-else"
  test "a user cannot read anyone else" do
    {user, _password} = Generators.Accounts.user()
    {other, _password} = Generators.Accounts.user()

    assert {:ok, results} = read_users(user)

    refute other.id in Enum.map(results, & &1.id),
           """
           A signed-in user can read another user's record.

           The read policy is `id == ^actor(:id)`. If this is failing, either a
           broader `authorize_if` was added or the filter is not being applied —
           and the symptom of the second is that every user is visible to
           everyone with no error anywhere.
           """
  end

  @tag subject: "Lagrange.Accounts.User/request-actor-refused-outright"
  test "a request with no actor is refused outright" do
    {_user, _password} = Generators.Accounts.user()

    # MEASURED: refused, not "returns an empty list". `authorize_if` on a filter
    # check with no actor cannot produce a filter, so the policy yields no
    # decision and the read is forbidden. Recorded because the two outcomes are
    # easy to conflate and only one of them is a refusal a caller can act on.
    assert {:error, %Ash.Error.Forbidden{}} = read_users(nil)
  end

  @tag subject: "Lagrange.Accounts.User/platform-operator-read-user"
  test "a platform operator can read every user" do
    {a, _password} = Generators.Accounts.user()
    {b, _password} = Generators.Accounts.user()

    assert {:ok, results} = read_users(Generators.Accounts.platform_admin())

    ids = Enum.map(results, & &1.id)
    assert a.id in ids
    assert b.id in ids
  end

  @tag subject: "Lagrange.Accounts.User/authentication-reads-affected"
  test "authentication's own reads are not affected" do
    # The bypass the installer left in place. Sign-in has to read the user it is
    # about to authenticate, and it does so *before* there is an actor — so if
    # the read policies displaced the bypass, nobody could sign in at all.
    #
    # ⚠️ Driven through `AshAuthentication.Strategy.action/4`, as the generated
    # route calls it: the bypass is keyed on the `ash_authentication?` context,
    # which only the library sets, so a hand-built read is correctly refused.
    {user, password} = Generators.Accounts.confirmed_user()

    strategy = AshAuthentication.Info.strategy!(User, :password)

    assert {:ok, signed_in} =
             AshAuthentication.Strategy.action(strategy, :sign_in, %{
               "email" => to_string(user.email),
               "password" => password
             })

    assert signed_in.id == user.id
  end
end
