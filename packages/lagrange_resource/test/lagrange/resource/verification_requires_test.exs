defmodule Lagrange.Resource.VerificationRequiresTest do
  @moduledoc """
  `verification/FR-1247`: an action's `requires` runs before its changes,
  through `Lagrange.Verification.Runtime`, and a violation names the
  subject, the check and the caller; an `ensures` sees the record before
  the write.
  """
  # protects: verification/FR-1247
  use ExUnit.Case, async: true

  defmodule Checks do
    @moduledoc false
    def period_open?(input, _record), do: Map.get(input, :period) != "closed"

    def dropped_by_amount?(result, changeset),
      do:
        Decimal.equal?(
          Decimal.sub(changeset.data.balance, result.balance),
          changeset.arguments.amount
        )
  end

  defmodule Domain do
    @moduledoc false
    use Ash.Domain, validate_config_inclusion?: false

    resources do
      allow_unregistered?(true)
    end
  end

  defmodule Account do
    @moduledoc false
    use Ash.Resource,
      domain: Domain,
      data_layer: Ash.DataLayer.Ets,
      extensions: [Lagrange.Resource.Verification]

    ets do
      private?(true)
    end

    attributes do
      uuid_primary_key(:id)
      attribute(:period, :string, public?: true)
      attribute(:balance, :decimal, default: Decimal.new(0), public?: true)
    end

    actions do
      defaults([:read])

      create :post do
        accept([:period, :balance])

        change(fn changeset, _context ->
          send(self(), :post_change_ran)
          changeset
        end)
      end

      update :withdraw do
        argument(:amount, :decimal, allow_nil?: false)
        change(atomic_update(:balance, expr(balance - ^arg(:amount))))
        require_atomic?(false)
      end

      update :withdraw_twice do
        argument(:amount, :decimal, allow_nil?: false)

        change(fn changeset, _context ->
          amount = Decimal.mult(changeset.arguments.amount, 2)

          Ash.Changeset.force_change_attribute(
            changeset,
            :balance,
            Decimal.sub(changeset.data.balance, amount)
          )
        end)

        require_atomic?(false)
      end
    end

    verification do
      requires(:post, {Checks, :period_open?})
      ensures(:withdraw, {Checks, :dropped_by_amount?})
      ensures(:withdraw_twice, {Checks, :dropped_by_amount?})
    end
  end

  setup do
    LagrangeTestKit.Config.with_config(:lagrange_resource, %{
      Lagrange.Verification.Runtime => [mode: :assert]
    })
  end

  defp post(period),
    do: Account |> Ash.Changeset.for_create(:post, %{period: period, balance: 10}) |> Ash.create()

  @tag scenario: "verification/FR-1247/S1"
  @tag subject: "verification/FR-1247/S1/a-precondition-holds"
  test "a post in an open period runs" do
    assert {:ok, %Account{period: "open"}} = post("open")
    assert_received :post_change_ran
  end

  @tag scenario: "verification/FR-1247/S2"
  @tag subject: "verification/FR-1247/S2/a-precondition-fails-in-test"
  test "a post in a closed period raises before any change, naming the subject, the check and the caller" do
    changeset = Ash.Changeset.new(Account)

    message =
      try do
        Ash.create!(changeset, %{period: "closed"}, action: :post)
        "no violation"
      rescue
        error -> Exception.message(error)
      end

    line = __ENV__.line - 6

    assert message =~ "#{inspect(Account)}.post"
    assert message =~ "requires #{inspect(Checks)}.period_open?/2 does not hold"
    assert message =~ "called from #{inspect(__MODULE__)}:#{line}"
    refute_received :post_change_ran
    assert Ash.read!(Account) == []
  end

  @tag scenario: "verification/FR-1247/S3"
  @tag subject: "verification/FR-1247/S3/an-ensures-sees-the-record-before"
  test "an ensures compares the balance before with the balance after, and the mutant fails it" do
    {:ok, account} = post("open")

    assert %{balance: balance} =
             account |> Ash.Changeset.for_update(:withdraw, %{amount: 3}) |> Ash.update!()

    assert Decimal.equal?(balance, 7)

    message =
      try do
        account |> Ash.Changeset.for_update(:withdraw_twice, %{amount: 3}) |> Ash.update!()
        "no violation"
      rescue
        error -> Exception.message(error)
      end

    assert message =~ "ensures #{inspect(Checks)}.dropped_by_amount?/2 does not hold"
  end
end
