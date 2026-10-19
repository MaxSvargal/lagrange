# A scenario test stops running the day its change is archived.

Code.require_file("support/passkeys.exs", __DIR__)

defmodule Axonn.Promoted.SignInWithPasskeys.CustomerPasskeysTest do
  @moduledoc """
  `accounts/FR-029/S1` to `S4`: a person's own passkeys through
  `Axonn.Accounts.Passkey`'s actions, with the person as actor.
  """
  use Axonn.Platform.DataCase, async: true
  use ExUnitProperties

  @moduletag app: :axonn

  alias Axonn.Platform.TestSupport.Generators
  alias Axonn.Promoted.SignInWithPasskeys.Passkeys

  @fields [:id, :user_id, :credential_id, :public_key, :sign_count, :name]

  defp customer!, do: elem(Generators.Accounts.confirmed_user(), 0)

  defp snapshot(passkey), do: Map.take(passkey, @fields)

  defp rename(passkey, name, actor) do
    passkey
    |> Ash.Changeset.for_update(:rename, %{name: name}, actor: actor)
    |> Ash.update()
  end

  defp remove(passkey, actor) do
    passkey
    |> Ash.Changeset.for_destroy(:remove, %{}, actor: actor)
    |> Ash.destroy()
  end

  defp names(actor), do: :customer |> Passkeys.mine(actor) |> Enum.map(& &1.name)

  defp normalise_destroy(:ok), do: :ok
  defp normalise_destroy({:ok, _}), do: :ok
  defp normalise_destroy(other), do: other

  describe "accounts/FR-029/S1" do
    @tag subject: "Axonn.Accounts.Passkey/added-passkey-is-listed-under"
    test "an added passkey is listed under its default name, then the new name, then not at all" do
      user = customer!()
      assert Passkeys.mine(:customer, user) == []

      soft = Passkeys.authenticator(user.id)
      assert {:ok, added} = Passkeys.register(:customer, user, soft)

      assert [listed] = Passkeys.mine(:customer, user)
      assert listed.id == added.id
      assert listed.name =~ "Passkey"
      assert listed.name =~ Integer.to_string(Date.utc_today().year)
      assert Passkeys.admitted?(Passkeys.sign_in_with(:customer, soft), user)

      assert {:ok, _renamed} = rename(listed, "Work laptop", user)
      assert names(user) == ["Work laptop"]

      assert :ok = remove(listed, user) |> normalise_destroy()
      assert names(user) == []
      assert Passkeys.stored(:customer, added.id) == nil

      Passkeys.refusal!(Passkeys.sign_in_with(:customer, soft))
    end

    @tag subject: "Axonn.Accounts.Passkey/authenticator-with-known-model-is"
    test "an authenticator with a known model is named after it" do
      user = customer!()
      known = Base.decode16!("ADCE000235BCC60A648B0B25F1F05503", case: :mixed)
      soft = Passkeys.authenticator(user.id, aaguid: known)

      assert {:ok, added} = Passkeys.register(:customer, user, soft)

      refute added.name =~ ~r/^Passkey\b/,
             "a known AAGUID still got the fallback name #{added.name}"

      assert String.trim(added.name) != ""
    end
  end

  describe "accounts/FR-029/S2" do
    @tag subject: "Axonn.Accounts.Passkey/person-reads-renames-and-removes"
    property "a person reads, renames and removes only their own passkeys" do
      check all(
              theirs <- integer(1..2),
              mine <- integer(0..1),
              action <- member_of([:mine, :get, :rename, :remove]),
              name <- string(:alphanumeric, min_length: 1, max_length: 20),
              max_runs: 16
            ) do
        owner = customer!()
        intruder = customer!()

        owned = for _ <- 1..theirs, do: elem(Passkeys.registered!(:customer, owner), 0)

        own =
          for _ <- List.duplicate(nil, mine),
              do: elem(Passkeys.registered!(:customer, intruder), 0)

        before = Enum.map(owned, &snapshot(Passkeys.stored(:customer, &1.id)))

        for target <- owned do
          attempt(action, target, intruder, name)
        end

        assert Enum.map(owned, &snapshot(Passkeys.stored(:customer, &1.id))) == before

        assert Enum.sort(Enum.map(Passkeys.mine(:customer, intruder), & &1.id)) ==
                 Enum.sort(Enum.map(own, & &1.id))

        assert Enum.sort(Enum.map(Passkeys.mine(:customer, owner), & &1.id)) ==
                 Enum.sort(Enum.map(owned, & &1.id))

        for passkey <- own do
          assert {:ok, renamed} = rename(passkey, name, intruder)
          assert renamed.name == name
        end
      end
    end
  end

  defp attempt(:mine, target, intruder, _name) do
    refute target.id in Enum.map(Passkeys.mine(:customer, intruder), & &1.id)

    filtered =
      Axonn.Accounts.Passkey
      |> Ash.Query.for_read(:mine, %{}, actor: intruder)
      |> Ash.Query.filter_input(%{id: %{eq: target.id}})
      |> Ash.read()

    assert match?({:ok, []}, filtered) or match?({:error, _}, filtered)
  end

  defp attempt(:get, target, intruder, _name) do
    case Ash.Resource.Info.primary_action(Axonn.Accounts.Passkey, :read) do
      nil ->
        attempt(:mine, target, intruder, nil)

      _read ->
        result = Ash.get(Axonn.Accounts.Passkey, target.id, actor: intruder)
        assert match?({:error, _}, result) or match?({:ok, nil}, result), inspect(result)
    end
  end

  defp attempt(:rename, target, intruder, name) do
    stored = Passkeys.stored(:customer, target.id)
    assert {:error, _} = rename(stored, name <> "-stolen", intruder)
  end

  defp attempt(:remove, target, intruder, _name) do
    stored = Passkeys.stored(:customer, target.id)
    assert {:error, _} = remove(stored, intruder)
  end

  describe "accounts/FR-029/S3" do
    @tag subject: "Axonn.Accounts.Passkey/credential-id-another-account-or"
    test "a credential id another account or the same account holds is refused" do
      holder = customer!()
      other = customer!()
      {held, soft} = Passkeys.registered!(:customer, holder)
      before = snapshot(Passkeys.stored(:customer, held.id))

      thief = Passkeys.authenticator(other.id, credential_id: soft.credential_id)
      assert {:error, _} = Passkeys.register(:customer, other, thief)

      again = Passkeys.authenticator(holder.id, credential_id: soft.credential_id)
      assert {:error, _} = Passkeys.register(:customer, holder, again)

      assert snapshot(Passkeys.stored(:customer, held.id)) == before

      assert Enum.count(Passkeys.stored(:customer), &(&1.credential_id == soft.credential_id)) ==
               1

      assert Passkeys.mine(:customer, other) == []
      assert Passkeys.admitted?(Passkeys.sign_in_with(:customer, soft), holder)

      assert {:ok, _fresh} = Passkeys.register(:customer, other, Passkeys.authenticator(other.id))

      assert {:ok, _second} =
               Passkeys.register(:customer, holder, Passkeys.authenticator(holder.id))
    end
  end

  describe "accounts/FR-029/S4" do
    @tag subject: "Axonn.Operators/operator-studio-account-is-refused"
    test "an operator's studio account is refused a passkey; an ordinary account is not" do
      {:ok, operator} =
        Axonn.Operators.create_operator(
          "pk-house-#{System.unique_integer([:positive])}@example.test",
          authorize?: false
        )

      {:ok, studio_account} = Axonn.Operators.studio_account(operator)

      assert {:error, _} =
               Passkeys.register(
                 :customer,
                 studio_account,
                 Passkeys.authenticator(studio_account.id)
               )

      assert Enum.filter(Passkeys.stored(:customer), &(&1.user_id == studio_account.id)) == []

      ordinary = customer!()

      assert {:ok, _passkey} =
               Passkeys.register(:customer, ordinary, Passkeys.authenticator(ordinary.id))
    end
  end
end
