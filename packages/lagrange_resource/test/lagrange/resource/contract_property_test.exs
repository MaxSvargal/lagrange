defmodule Lagrange.Resource.ContractPropertyTest do
  @moduledoc """
  `verification/FR-1248`: an action's derived property draws its inputs,
  keeps those its `requires` accepts, and holds its `ensures` and every
  invariant whose `after` names it.
  """
  # protects: verification/FR-1248
  use ExUnit.Case, async: true

  alias Lagrange.Examples.Properties

  defmodule Checks do
    @moduledoc false
    def grew_by_amount?(result, changeset),
      do: result.balance == changeset.data.balance + changeset.arguments.amount

    def never?(_input, _record), do: false
    def even?(input, _record), do: rem(input.amount, 2) == 0
    def odd?(result, changeset), do: rem(changeset.arguments.amount, 2) == 0 and result != nil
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
      extensions: [Lagrange.Resource.Verification, Lagrange.Resource.Invariants]

    ets do
      private?(true)
    end

    attributes do
      uuid_primary_key(:id)
      attribute(:tenant_id, :uuid, allow_nil?: false, public?: true)

      attribute(:balance, :integer, allow_nil?: false, public?: true)

      attribute(:credit, :integer,
        allow_nil?: false,
        public?: true,
        constraints: [min: -2000, max: 500]
      )
    end

    actions do
      defaults([:read, create: [:tenant_id, :balance, :credit]])

      update :deposit do
        require_atomic?(false)
        argument(:amount, :integer, allow_nil?: false, constraints: [min: 1, max: 1000])
        change(fn changeset, _ -> add(changeset, min(changeset.arguments.amount, 100)) end)
      end

      update :deposit_exactly do
        require_atomic?(false)
        argument(:amount, :integer, allow_nil?: false, constraints: [min: 1, max: 1000])
        change(fn changeset, _ -> add(changeset, changeset.arguments.amount) end)
      end

      update :post do
        require_atomic?(false)
        argument(:amount, :integer, allow_nil?: false, constraints: [min: 1, max: 1000])
        change(fn changeset, _ -> add(changeset, 1) end)
      end

      update :post_even do
        require_atomic?(false)
        argument(:amount, :integer, allow_nil?: false, constraints: [min: 1, max: 1000])
        change(fn changeset, _ -> add(changeset, 1) end)
      end

      update :withdraw do
        require_atomic?(false)
        argument(:amount, :integer, allow_nil?: false, constraints: [min: 1, max: 1000])
        change(fn changeset, _ -> draw(changeset) end)
      end

      update :withdraw_guarded do
        require_atomic?(false)
        argument(:amount, :integer, allow_nil?: false, constraints: [min: 1, max: 1000])

        change(fn changeset, _ ->
          if changeset.arguments.amount > changeset.data.credit,
            do: Ash.Changeset.add_error(changeset, field: :amount, message: "is over the credit"),
            else: draw(changeset)
        end)
      end
    end

    verification do
      outcomes(:deposit, [:ok])
      ensures(:deposit, {Checks, :grew_by_amount?})
      outcomes(:deposit_exactly, [:ok])
      ensures(:deposit_exactly, {Checks, :grew_by_amount?})
      outcomes(:post, [:ok])
      requires(:post, {Checks, :never?})
      requires(:post_even, {Checks, :even?})
      ensures(:post_even, {Checks, :odd?})
      outcomes(:withdraw, [:ok])
      outcomes(:withdraw_guarded, [:ok, {:invalid, :amount}])
    end

    invariants do
      invariant(:non_negative,
        holds: expr(credit >= 0),
        after: [:withdraw, :withdraw_guarded],
        enforce: :report,
        explain: "The credit is below zero."
      )
    end

    defp add(changeset, amount),
      do:
        Ash.Changeset.force_change_attribute(
          changeset,
          :balance,
          changeset.data.balance + amount
        )

    defp draw(changeset),
      do:
        Ash.Changeset.force_change_attribute(
          changeset,
          :credit,
          changeset.data.credit - changeset.arguments.amount
        )
  end

  setup do
    LagrangeTestKit.Config.with_config(:lagrange_resource, %{
      Lagrange.Verification.Runtime => [mode: :assert]
    })
  end

  defp property(action) do
    Properties.outcome(Account, action, %{file: __ENV__.file, line: __ENV__.line},
      product: Lagrange.Resource.Test.ExamplesProduct
    )
  end

  defp failure(action),
    do: assert_raise(ExUnit.AssertionError, fn -> property(action) end).message

  @tag scenario: "verification/FR-1248/S1"
  @tag subject: "verification/FR-1248/S1/a-broken-postcondition"
  test "a postcondition broken above 100 fails with a shrunk input of 101" do
    assert :ok = property(:deposit_exactly)

    message = failure(:deposit)
    assert message =~ "ensures #{inspect(Checks)}.grew_by_amount?/2 does not hold"
    assert message =~ "input: %{amount: 101}"
  end

  @tag scenario: "verification/FR-1248/S2"
  @tag subject: "verification/FR-1248/S2/a-precondition-admits-nothing"
  test "a precondition that admits no draw fails naming the action and the check" do
    message = failure(:post)
    assert message =~ "#{inspect(Account)}.post"
    assert message =~ "never?"
    assert message =~ "no draw"
  end

  @tag subject: "verification/FR-1248/draws-are-kept-by-requires"
  test "an action without outcomes holds its contract over the draws its requires keeps" do
    assert Properties.derives?({Account, :post_even})
    refute Properties.derives?({Account, :create})
    assert :ok = property(:post_even)
  end

  @tag scenario: "verification/FR-1248/S3"
  @tag subject: "verification/FR-1248/S3/an-invariant-the-action-breaks"
  test "an invariant whose after names the action is held, and a guarded action keeps it" do
    assert :ok = property(:withdraw_guarded)
    assert failure(:withdraw) =~ "non_negative"
  end
end
