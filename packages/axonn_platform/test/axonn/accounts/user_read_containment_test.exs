# This file graded a contract scenario for `organization-settings` and stopped
# running the day that change was archived. It is here rather than rewritten
# because nothing else in the suite grades this behaviour: a `git grep` over
# `apps/*/test` for the actions it exercises matched no other file.
# `Axonn.OpenspecCheck.ArchivedScenarios` holds the pair together, and
# the `@tag scenario:` lines below are kept so the criterion each assertion
# answers stays readable from the test itself.

defmodule Axonn.Accounts.UserReadContainmentTest do
  @moduledoc """
  `accounts/FR-005/S2` — adding the member read to `Axonn.Accounts.User` widened
  nothing else on the account store.

  Frozen (Principle X). This is the regression SCR-001 was written for rather
  than the policy simply relaxed. `Axonn.Accounts.User` is the resource
  authentication reads: `get_by_subject` runs on every authenticated request,
  `get_by_email` is the local-identity lookup, and `sign_in_with_password` is
  the sign-in itself. A bypass written against `action_type(:read)` instead of
  one action — or placed above the `AshAuthenticationInteraction` line — hands
  every account on the platform to any member of any organization, and the
  policy count is identical either way.

  ⚠️ **Asserted per action against the actions themselves**: reading where a
  `bypass` sits in the source proves nothing about what Ash does with it.
  """
  use Axonn.Platform.DataCase, async: true

  alias Axonn.Accounts
  alias Axonn.Accounts.User
  alias Axonn.Platform.TestSupport.Generators

  setup do
    tenant_id = Ash.UUID.generate()

    {alice, _} = Generators.Accounts.user()
    {bob, bob_password} = Generators.Accounts.confirmed_user()

    Generators.Accounts.membership(alice, tenant_id)
    Generators.Accounts.membership(bob, tenant_id)

    %{tenant_id: tenant_id, alice: alice, bob: bob, bob_password: bob_password}
  end

  describe "the default read admits an account to itself alone" do
    @tag scenario: "accounts/FR-005/S2"
    @tag subject: "Axonn.Accounts.User/fellow-member-gain-account-store"
    test "a fellow member does not gain the account store", ctx do
      assert {:ok, [%{id: id}]} = Ash.read(User, actor: ctx.alice)
      assert id == ctx.alice.id
    end

    @tag scenario: "accounts/FR-005/S2"
    @tag subject: "Axonn.Accounts.User/actorless-read-still-reads-nothing"
    test "an actorless read still reads nothing", _ctx do
      # Refused rather than filtered to nothing: with no actor there is no
      # `^actor(:id)` to compare, and Ash forbids the read outright. MEASURED
      # before this change and again after it.
      assert {:error, %Ash.Error.Forbidden{}} = Ash.read(User, actor: nil)
    end
  end

  describe "get_by_email admits exactly whom it admitted before" do
    @tag scenario: "accounts/FR-005/S2"
    @tag subject: "Axonn.Accounts.User/fellow-member-still-look-account"
    test "a fellow member still cannot look an account up by address", ctx do
      # MEASURED before this change and again after it: `NotFound`. The email
      # a member may now learn is one they get from the roster read, which is
      # scoped to their own organization — not from a lookup that would answer
      # for any address on the platform.
      assert {:error, %Ash.Error.Invalid{errors: [%Ash.Error.Query.NotFound{}]}} =
               Accounts.get_user_by_email(ctx.bob.email, actor: ctx.alice)
    end

    @tag subject: "Axonn.Accounts.User/account-itself-still-looks-itself"
    test "the account itself still looks itself up", ctx do
      assert {:ok, %{id: id}} = Accounts.get_user_by_email(ctx.bob.email, actor: ctx.bob)
      assert id == ctx.bob.id
    end

    @tag scenario: "accounts/FR-005/S2"
    @tag subject: "Axonn.Accounts.User/actorless-lookup-still-finds-nothing"
    test "an actorless lookup still finds nothing", ctx do
      # Forbidden rather than `NotFound`, for the reason the default read is:
      # with no actor the policy has nothing to compare and refuses before any
      # filter runs. The two shapes are different answers to "did you learn
      # anything" only in form.
      assert {:error, %Ash.Error.Forbidden{}} =
               Accounts.get_user_by_email(ctx.bob.email, actor: nil)
    end
  end

  describe "get_by_subject admits exactly whom it admitted before" do
    @tag scenario: "accounts/FR-005/S2"
    @tag subject: "Axonn.Accounts.User/fellow-member-resolve-another-account"
    test "a fellow member cannot resolve another account's subject", ctx do
      # `get?(true)` over a filter check, so the answer is absence rather than
      # refusal: Alice is admitted to the action and the filter leaves no row.
      # She learns nothing about Bob either way.
      assert {:ok, nil} = get_by_subject(ctx.bob, actor: ctx.alice)
    end

    @tag subject: "Axonn.Accounts.User/authentication-path-still-resolves"
    test "the authentication path still resolves it", ctx do
      # The strategies run this with `ash_authentication?` in the context, which
      # is the first bypass in the resource. If this stops working, sessions
      # stop resolving on every request.
      assert {:ok, %{id: id}} =
               get_by_subject(ctx.bob, authorize?: false)

      assert id == ctx.bob.id
    end
  end

  describe "sign_in_with_password admits exactly whom it admitted before" do
    # ⚠️ Driven through `AshAuthentication.Strategy.action/4`, as the generated
    # route calls it: the bypass is keyed on the `ash_authentication?` context
    # (see `Axonn.Accounts.UserPolicyTest`), so a hand-built read is refused.
    @tag scenario: "accounts/FR-005/S2"
    @tag subject: "Axonn.Accounts.User/correct-password-still-signs"
    test "the correct password still signs in", ctx do
      assert {:ok, signed_in} = sign_in(ctx.bob.email, ctx.bob_password)
      assert signed_in.id == ctx.bob.id
    end

    @tag scenario: "accounts/FR-005/S2"
    @tag subject: "Axonn.Accounts.User/wrong-password-still-refused"
    test "a wrong password is still refused", ctx do
      # And membership is not a credential: the widened action is a read of
      # this resource, and nothing about holding a grant may substitute for
      # knowing the password.
      assert {:error, _} = sign_in(ctx.bob.email, "not-the-password")
    end
  end

  defp get_by_subject(user, opts) do
    subject = AshAuthentication.user_to_subject(user)

    User
    |> Ash.Query.for_read(:get_by_subject, %{subject: subject}, Keyword.take(opts, [:actor]))
    |> Ash.read_one(Keyword.drop(opts, [:actor]))
  end

  defp sign_in(email, password) do
    strategy = AshAuthentication.Info.strategy!(User, :password)

    AshAuthentication.Strategy.action(strategy, :sign_in, %{
      "email" => to_string(email),
      "password" => password
    })
  end
end
