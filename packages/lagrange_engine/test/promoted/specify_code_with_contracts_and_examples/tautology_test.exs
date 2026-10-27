defmodule Lagrange.Promoted.SpecifyCodeWithContractsAndExamples.TautologyTest do
  @moduledoc """
  `verification/FR-006`: the tautology lint refuses an `ensures` that runs
  its own action, and an `expect` the subject computes, and passes their
  honest neighbours.
  """
  use ExUnit.Case, async: true

  @declaration """
  defmodule Fx.Checks do
    def withdrew?(record, changeset) do
      again =
        changeset.data
        |> Ash.Changeset.for_update(:withdraw, %{amount: changeset.arguments.amount})
        |> Ash.update!()

      record.balance == again.balance
    end

    def dropped?(record, changeset) do
      record.balance == changeset.data.balance - changeset.arguments.amount
    end
  end

  defmodule Fx.Ledger do
    use Ash.Resource, extensions: [Lagrange.Resource.Verification]

    actions do
      update :withdraw do
        argument(:amount, :integer)
      end

      update :deposit do
        argument(:amount, :integer)
      end
    end

    verification do
      ensures(:withdraw, {Fx.Checks, :withdrew?})
      ensures(:deposit, {Fx.Checks, :dropped?})
    end
  end
  """

  @companion """
  defmodule Fx.LedgerDepositExamples do
    use Lagrange.Examples, for: {Fx.Ledger, :deposit}

    example :echoes do
      given ledger: {Fx.Ledger, balance: 3}
      on :ledger
      input amount: 5
      expect Fx.Ledger |> Ash.Changeset.for_update(:deposit, %{amount: 5}) |> Ash.update!()
    end

    example :adds_five do
      given ledger: {Fx.Ledger, balance: 3}
      on :ledger
      input amount: 5
      expect %{balance: 8}
    end
  end
  """

  @tag scenario: "verification/FR-006/S1"
  @tag subject: "verification/FR-006/S1/an-ensures-whose-check-runs-its-own"
  test "an ensures whose check runs its own action is reported with the call" do
    findings =
      Lagrange.Examples.Tautology.findings([
        {"lib/fx/checks.ex", @declaration}
      ])

    assert [finding] = Enum.filter(findings, &(&1.kind == :ensures))
    assert finding.subject == "Fx.Ledger.withdraw"
    assert finding.check =~ "withdrew?"
    assert finding.call =~ ":withdraw"
    refute Enum.any?(findings, &(&1.subject == "Fx.Ledger.deposit"))
  end

  @tag scenario: "verification/FR-006/S2"
  @tag subject: "verification/FR-006/S2/an-expect-computed-by-the-subject-is"
  test "an expect computed by the subject is reported with the example and the call" do
    findings =
      Lagrange.Examples.Tautology.findings([
        {"lib/fx/checks.ex", @declaration},
        {"test/fx/ledger_deposit_examples_test.exs", @companion}
      ])

    assert [finding] = Enum.filter(findings, &(&1.kind == :expect))
    assert finding.example == "Fx.Ledger.deposit/echoes"
    assert finding.call =~ ":deposit"
  end
end
