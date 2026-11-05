# stops running the day its change is archived, and nothing in the daily
# suite graded these scenarios, so the file itself is the promotion target.

defmodule Contract.ConfirmationGateTest do
  @moduledoc """
  `accounts/FR-017` — registering creates an account and admits nobody until the
  address is confirmed.

  Four scenarios, one `describe` each, tagged with `@describetag` rather than
  `@moduletag`: `contract.yaml` maps all four ids onto this one file, and
  `mix gatehouse.openspec.ash_verify` runs it once per id with `--only scenario:<id>`. A
  `@moduletag` would make every id run every test, so a scenario could be
  reported green on the strength of another scenario's assertions.

  ## Why this file is domain-level, and what "no session" means here

  The gate is an option on the password strategy (`require_confirmed_with`), not
  a branch in the controller that happens to call it, so it is graded against
  `Lagrange.Accounts.User` directly — `contract.yaml` says so in as many words.

  That fixes what `S1`'s "the request is left with no session" can mean in
  `apps/axonn`, which has no requests. The domain half of the claim is that the
  identity registration produces **cannot be used to obtain one**: the address is
  unconfirmed, and the password it was registered with is refused by the same
  strategy the front door signs in through. The request half — the controller not
  storing a session for the `{:password, :register}` activity — is the surface's
  to keep, and `studio/FR-206` grades the panel that shows the wait.

  ## Why `S2` refuses twice

  "Refuse everybody with one message" satisfies a test that only asks whether an
  unconfirmed address was turned away. So `S2` also presents a **wrong** password
  to the same account and requires the two refusals to differ: the unconfirmed
  one names the confirmation field, the wrong-password one does not. `S3` is the
  other side of the same guard — an account whose address is confirmed is
  admitted exactly as before — and `contract.yaml` calls it the positive control
  that keeps "lock everyone out" from grading green.

  ## Reading the refusal

  `AshAuthentication` reports a refused sign-in as an `AuthenticationFailed`
  whose `caused_by` is the reason, and the layers it is wrapped in are not the
  same at every call site (see `tasks.md` 5.3, which says the two shapes differ
  today and that the library is free to make them symmetric). `causes/1` below
  therefore walks the whole error tree and the assertions name the reason struct,
  never a nesting depth.
  """

  use Lagrange.Platform.DataCase, async: true

  alias AshAuthentication.Errors.UnconfirmedUser
  alias Lagrange.Accounts.LocalIdentity
  alias Lagrange.Accounts.User
  alias Lagrange.Platform.TestSupport.Generators

  describe "accounts/FR-017/S1 — registering starts no session" do
    @describetag scenario: "accounts/FR-017/S1"

    test "the account exists, unconfirmed, and its own password admits nobody" do
      {user, password} = Generators.Accounts.user()
      address = to_string(user.email)

      # The account exists — as a row, not only as the struct the create returned.
      stored = Ash.get!(User, user.id, authorize?: false)
      assert to_string(stored.email) == address

      # Nobody confirmed it: `confirm_on_create?` with `require_interaction?`
      # sends a link, it does not set the field.
      assert is_nil(stored.confirmed_at)

      # And the credential registration just made is not a way in.
      assert {:error, _refusal} = sign_in(address, password)
    end
  end

  describe "accounts/FR-017/S2 — an unconfirmed address is refused, and told why" do
    @describetag scenario: "accounts/FR-017/S2"

    test "the refusal names confirmation, and is not the refusal a wrong password gets" do
      {user, password} = Generators.Accounts.user()
      address = to_string(user.email)
      assert is_nil(user.confirmed_at)

      assert {:error, refusal} = sign_in(address, password)

      unconfirmed = Enum.find(causes(refusal), &is_struct(&1, UnconfirmedUser))

      assert unconfirmed,
             "the correct password on an unconfirmed address was refused, but not for being unconfirmed: " <>
               inspect(refusal)

      assert Exception.message(unconfirmed) =~ "confirmed"

      # Tied to the field this deployment confirms with, so a gate wired to some
      # other field cannot satisfy the scenario.
      assert unconfirmed.confirmation_field == :confirmed_at

      # The discriminator. Without it, refusing everyone identically grades green.
      assert {:error, wrong_password} = sign_in(address, password <> "-not-it")

      refute Enum.any?(causes(wrong_password), &is_struct(&1, UnconfirmedUser)),
             "a wrong password was refused for being unconfirmed, so the two refusals say the same thing"
    end
  end

  describe "accounts/FR-017/S3 — a confirmed address is admitted" do
    @describetag scenario: "accounts/FR-017/S3"

    test "the same account, once confirmed, signs in and is handed a token" do
      {user, password} = Generators.Accounts.user()
      address = to_string(user.email)

      # ⚠️ The field is set directly rather than by redeeming a confirmation
      # token. What confirms an address is `accounts/FR-018`'s subject; this
      # scenario's claim is only that an address the add-on HAS confirmed is
      # admitted, and the strategy reads the field, not the route that wrote it.
      confirmed = Ash.Seed.update!(user, %{confirmed_at: DateTime.utc_now()})
      assert confirmed.confirmed_at

      assert {:ok, signed_in} = sign_in(address, password)
      assert signed_in.id == user.id
      assert is_binary(token(signed_in)), "sign-in succeeded but minted no session token"
    end
  end

  describe "accounts/FR-017/S4 — the first-run identity is unaffected" do
    @describetag scenario: "accounts/FR-017/S4"

    test "an established local identity is confirmed as it is created, and signs in at once" do
      address = "owner-#{System.unique_integer([:positive])}@localhost"
      password = "the-owner-of-this-machine"

      assert {:ok, user, :created} = LocalIdentity.establish(email: address, password: password)

      # `:establish_local_identity` is in the add-on's `auto_confirm_actions`
      # because there is no mailbox behind a self-contained deployment. Holding
      # it behind a confirmation it can never receive locks the install out of
      # itself on first boot.
      assert user.confirmed_at

      assert {:ok, signed_in} = sign_in(address, password)
      assert signed_in.id == user.id
      assert is_binary(token(signed_in))
    end
  end

  # The same call the front door makes: the strategy's own sign-in, not a
  # hand-written read of the resource.
  defp sign_in(address, password) do
    User
    |> AshAuthentication.Info.strategy!(:password)
    |> AshAuthentication.Strategy.action(:sign_in, %{
      "email" => address,
      "password" => password
    })
  end

  defp token(%{__metadata__: metadata}), do: Map.get(metadata, :token)

  # Every reason struct in an error tree, at any depth. The assertions name the
  # reason; nothing here asserts on how deeply the library happened to wrap it.
  defp causes(error), do: error |> walk() |> Enum.uniq()

  defp walk(%_struct{} = error) do
    nested =
      [:errors, :caused_by, :error]
      |> Enum.flat_map(fn key -> error |> Map.get(key) |> List.wrap() end)
      |> Enum.filter(&is_struct/1)
      |> Enum.flat_map(&walk/1)

    [error | nested]
  end

  defp walk(_not_a_struct), do: []
end
