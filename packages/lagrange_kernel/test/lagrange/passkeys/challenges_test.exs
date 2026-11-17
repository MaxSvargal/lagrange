defmodule Lagrange.Passkeys.ChallengesTest do
  @moduledoc """
  A passkey challenge is spent once, by one caller, and never after it
  expires (`accounts/FR-028/S2`), for each resource `Lagrange.Passkeys.Challenges`
  serves. The concurrent half needs separate connections, so it runs
  `:real_schemas`.
  """
  # Sync: shared_sandbox -- the :real_schemas sweep truncates every public table.
  use Lagrange.Platform.DataCase, async: false
  use ExUnitProperties

  @moduletag :real_schemas

  alias Lagrange.Passkeys.Challenges

  for {realm, resource, field, worker} <- [
        {:accounts, Lagrange.Accounts.PasskeyChallenge, :user_id,
         Lagrange.Accounts.Workers.PasskeyChallengeExpiryWorker},
        {:operators, Lagrange.Operators.PasskeyChallenge, :operator_id,
         Lagrange.Operators.Workers.PasskeyChallengeExpiryWorker}
      ] do
    describe "#{realm}" do
      @resource resource
      @field field
      @worker worker

      @tag subject: "Lagrange.Passkeys.Challenges/n-concurrent-spends-one-caller/#{realm}"
      property "N concurrent spends of one challenge return it to exactly one caller" do
        check all(n <- integer(2..20), owned? <- boolean(), max_runs: 10) do
          owner = if owned?, do: Ecto.UUID.generate()
          {:ok, challenge} = Challenges.issue(@resource, :register, owner && {@field, owner})

          results =
            1..n
            |> Task.async_stream(
              fn _ -> Challenges.spend(@resource, challenge.id, :register, {@field, owner}) end,
              max_concurrency: n,
              ordered: false
            )
            |> Enum.map(fn {:ok, result} -> result end)

          assert [{:ok, %{id: id, challenge: bytes}}] =
                   Enum.filter(results, &match?({:ok, _}, &1))

          assert id == challenge.id
          assert bytes == challenge.challenge
          assert Enum.count(results, &(&1 == :error)) == n - 1
        end
      end

      @tag subject: "Lagrange.Passkeys.Challenges/issued-holds-32-random-bytes/#{realm}"
      test "an issued challenge holds 32 random bytes and expires in five minutes" do
        asked = System.system_time(:second)
        {:ok, a} = Challenges.issue(@resource, :sign_in)
        issued = System.system_time(:second)
        {:ok, b} = Challenges.issue(@resource, :sign_in)

        assert byte_size(a.challenge) == 32
        assert a.challenge != b.challenge
        assert DateTime.to_unix(a.expires_at) in (asked + 300)..(issued + 300)
      end

      @tag subject: "Lagrange.Passkeys.Challenges/expired-never-spent-expunged/#{realm}"
      test "an expired challenge is never spent, and expunge removes only expired rows" do
        expired =
          Ash.Seed.seed!(@resource, %{
            challenge: :crypto.strong_rand_bytes(32),
            ceremony: :sign_in,
            expires_at: DateTime.add(DateTime.utc_now(), -1, :second)
          })

        {:ok, live} = Challenges.issue(@resource, :sign_in)

        assert Challenges.spend(@resource, expired.id, :sign_in, {@field, nil}) == :error

        assert :ok = @worker.perform(%Oban.Job{args: %{}})
        assert [%{id: id}] = Ash.read!(@resource, authorize?: false)
        assert id == live.id
      end

      @tag subject: "Lagrange.Passkeys.Challenges/spent-only-for-own-ceremony-owner/#{realm}"
      test "a challenge is spent only for its own ceremony and owner" do
        owner = Ecto.UUID.generate()
        {:ok, challenge} = Challenges.issue(@resource, :register, {@field, owner})

        for {id, ceremony, by} <- [
              {challenge.id, :sign_in, owner},
              {challenge.id, :register, nil},
              {challenge.id, :register, Ecto.UUID.generate()},
              {"not-a-uuid", :register, owner}
            ] do
          assert Challenges.spend(@resource, id, ceremony, {@field, by}) == :error
        end

        assert {:ok, _} = Challenges.spend(@resource, challenge.id, :register, {@field, owner})
      end

      @tag subject: "Lagrange.Passkeys.Challenges/no-actor-reads/#{realm}"
      test "no actor reads a challenge" do
        {:ok, _} = Challenges.issue(@resource, :sign_in)

        assert {:error, %Ash.Error.Forbidden{}} =
                 Ash.read(@resource, actor: %{id: Ecto.UUID.generate()})
      end
    end
  end
end
