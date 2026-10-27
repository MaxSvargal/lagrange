unless Code.ensure_loaded?(Lagrange.Promoted.SpecifyCodeWithContractsAndExamples.Fixtures),
  do: Code.require_file("fixtures.exs", __DIR__)

defmodule Lagrange.Promoted.SpecifyCodeWithContractsAndExamples.CompanionTest do
  @moduledoc """
  `verification/FR-001`, `verification/FR-003` and `verification/FR-011`:
  a companion's examples run as tests named by subject key, a companion
  for nothing refuses to compile, an uncovered declaration is reported,
  and the report counts setup escapes.
  """
  # Sync: compiles_modules -- compiles fixture modules into the node's one code server
  use Lagrange.Engine.Test.DataCase, async: false

  alias Lagrange.Promoted.SpecifyCodeWithContractsAndExamples.Fixtures

  defp deposit_companion(examples) do
    assert {:ok, _} = Fixtures.ensure(:ledger)
    name = Fixtures.unique("DepositExamples")

    source = """
    defmodule #{name} do
      use Lagrange.Examples, for: {__FX__.Ledger, :deposit}, register: false

    #{examples}
    end
    """

    assert {:ok, _} = Fixtures.compile(source)
    Module.concat([name])
  end

  defp key(action, example), do: "#{inspect(Fixtures.fx("Ledger"))}.#{action}/#{example}"

  @tag scenario: "verification/FR-001/S1"
  @tag subject: "verification/FR-001/S1/an-example-runs-as-a-test-named"
  test "an example runs as a test named and tagged by its subject key" do
    companion =
      deposit_companion("""
        example :adds_five do
          given ledger: {__FX__.Ledger, balance: 3}
          on :ledger
          input amount: 5
          expect %{balance: 8}
        end

        example :claims_nine do
          given ledger: {__FX__.Ledger, balance: 3}
          on :ledger
          input amount: 5
          expect %{balance: 9}
        end
      """)

    key = key(:deposit, :adds_five)
    test = Fixtures.test_for(companion, key)
    assert test, "the companion holds a test tagged subject: #{key}"
    assert test.name == :"test #{key}"

    Fixtures.run_test(companion, test)

    wrong = Fixtures.test_for(companion, key(:deposit, :claims_nine))
    assert wrong, "the companion holds the claims_nine example"

    assert_raise ExUnit.AssertionError, fn -> Fixtures.run_test(companion, wrong) end
  end

  @tag scenario: "verification/FR-001/S2"
  @tag subject: "verification/FR-001/S2/a-companion-for-an-action-its-resource"
  test "a companion for an action its resource lacks refuses to compile" do
    assert {:ok, _} = Fixtures.ensure(:ledger)
    name = Fixtures.unique("NowhereExamples")

    source = """
    defmodule #{name} do
      use Lagrange.Examples, for: {__FX__.Ledger, :transfer_out}, register: false

      example :moves do
        given ledger: {__FX__.Ledger, balance: 3}
        on :ledger
      end
    end
    """

    assert {:error, message} = Fixtures.compile(source)
    assert message =~ "transfer_out"
    assert message =~ "Ledger"
  end

  @tag scenario: "verification/FR-003/S1"
  @tag subject: "verification/FR-003/S1/a-declaration-with-outcomes-and-no-companion"
  test "a declaration with outcomes and no companion is listed, a covered one is not" do
    companion =
      deposit_companion("""
        example :adds_one do
          given ledger: {__FX__.Ledger, balance: 0}
          on :ledger
          input amount: 1
        end
      """)

    ledger = Fixtures.fx("Ledger")
    uncovered = Lagrange.Examples.Coverage.uncovered([ledger], [companion])

    assert "#{inspect(ledger)}.withdraw" in uncovered
    refute "#{inspect(ledger)}.deposit" in uncovered
  end

  @tag scenario: "verification/FR-011/S1"
  @tag subject: "verification/FR-011/S1/the-report-counts-examples-and-setup-escapes"
  test "the report counts examples and setup escapes, and setup runs after the built state" do
    companion =
      deposit_companion("""
        example :plain do
          given ledger: {__FX__.Ledger, balance: 3}
          on :ledger
          input amount: 1
        end

        example :escaped do
          given ledger: {__FX__.Ledger, balance: 3}
          on :ledger
          input amount: 1
          setup {__FX__.Setup, :note}
        end
      """)

    assert %{examples: 2, setup: 1} = Lagrange.Examples.Report.counts([companion])

    Fixtures.run_test(companion, Fixtures.test_for(companion, key(:deposit, :escaped)))

    assert_received {:setup_ran, built}
    assert built.ledger.balance == 3
    assert built.tenant
  end
end
