defmodule Axonn.Operators.PasskeyChallengeTest do
  @moduledoc """
  A passkey challenge is spent once, by one caller, and never after it
  expires (`accounts/FR-028/S2`). The concurrent half needs
  separate connections, so it runs `:real_schemas` as
  `Axonn.Engine.DirectiveExactlyOnceTest` does.
  """
  # keep:real_schemas -- concurrent spends need separate connections
  use Axonn.Platform.DataCase, async: false
  use ExUnitProperties

  @moduletag :real_schemas

  alias Axonn.Operators.PasskeyChallenge
  alias Axonn.Passkeys.Challenges

  property "N concurrent spends of one challenge return it to exactly one caller" do
    check all(n <- integer(2..20), owned? <- boolean(), max_runs: 10) do
      owner = if owned?, do: Ecto.UUID.generate()

      {:ok, challenge} =
        Challenges.issue(PasskeyChallenge, :register, owner && {:operator_id, owner})

      results =
        1..n
        |> Task.async_stream(
          fn _ ->
            Challenges.spend(PasskeyChallenge, challenge.id, :register, {:operator_id, owner})
          end,
          max_concurrency: n,
          ordered: false
        )
        |> Enum.map(fn {:ok, result} -> result end)

      assert [{:ok, %PasskeyChallenge{id: id}}] = Enum.filter(results, &match?({:ok, _}, &1))
      assert id == challenge.id

      assert {:ok, %PasskeyChallenge{challenge: bytes}} =
               Enum.find(results, &match?({:ok, _}, &1))

      assert bytes == challenge.challenge
      assert Enum.count(results, &(&1 == :error)) == n - 1
    end
  end

  test "an issued challenge holds 32 random bytes and expires in five minutes" do
    {:ok, a} = Challenges.issue(PasskeyChallenge, :sign_in)
    {:ok, b} = Challenges.issue(PasskeyChallenge, :sign_in)

    assert byte_size(a.challenge) == 32
    assert a.challenge != b.challenge
    assert_in_delta DateTime.diff(a.expires_at, DateTime.utc_now()), 300, 5
  end

  test "an expired challenge is never spent, and expunge removes only expired rows" do
    past = DateTime.add(DateTime.utc_now(), -1, :second)

    expired =
      Ash.Seed.seed!(PasskeyChallenge, %{
        challenge: :crypto.strong_rand_bytes(32),
        ceremony: :sign_in,
        expires_at: past
      })

    {:ok, live} = Challenges.issue(PasskeyChallenge, :sign_in)

    assert Challenges.spend(PasskeyChallenge, expired.id, :sign_in, {:operator_id, nil}) == :error

    assert :ok =
             Axonn.Operators.Workers.PasskeyChallengeExpiryWorker.perform(%Oban.Job{args: %{}})

    assert [%{id: id}] = Ash.read!(PasskeyChallenge, authorize?: false)
    assert id == live.id
  end

  test "a challenge is spent only for its own ceremony and owner" do
    owner = Ecto.UUID.generate()
    {:ok, challenge} = Challenges.issue(PasskeyChallenge, :register, {:operator_id, owner})

    assert Challenges.spend(PasskeyChallenge, challenge.id, :sign_in, {:operator_id, owner}) ==
             :error

    assert Challenges.spend(PasskeyChallenge, challenge.id, :register, {:operator_id, nil}) ==
             :error

    assert Challenges.spend(
             PasskeyChallenge,
             challenge.id,
             :register,
             {:operator_id, Ecto.UUID.generate()}
           ) == :error

    assert Challenges.spend(PasskeyChallenge, "not-a-uuid", :register, {:operator_id, owner}) ==
             :error

    assert {:ok, _} =
             Challenges.spend(PasskeyChallenge, challenge.id, :register, {:operator_id, owner})
  end

  test "no actor reads a challenge" do
    {:ok, _} = Challenges.issue(PasskeyChallenge, :sign_in)

    assert {:error, %Ash.Error.Forbidden{}} =
             Ash.read(PasskeyChallenge, actor: %{id: Ecto.UUID.generate()})
  end
end
