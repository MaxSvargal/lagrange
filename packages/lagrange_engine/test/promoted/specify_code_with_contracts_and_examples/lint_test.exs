unless Code.ensure_loaded?(Lagrange.Promoted.SpecifyCodeWithContractsAndExamples.Fixtures),
  do: Code.require_file("fixtures.exs", __DIR__)

defmodule Lagrange.Promoted.SpecifyCodeWithContractsAndExamples.LintTest do
  @moduledoc """
  `verification/FR-009` and `verification/FR-010`: the examples lint
  passes and counts an `untested` reason and names a changed action with
  neither; the overlap check reports two tests sharing a key and counts a
  test with none.
  """
  # Sync: compiles_modules -- compiles fixture modules into the node's one code server
  use ExUnit.Case, async: false

  alias Lagrange.Promoted.SpecifyCodeWithContractsAndExamples.Fixtures

  defp ledger_key(action), do: "#{inspect(Fixtures.fx("Ledger"))}.#{action}"

  @tag scenario: "verification/FR-009/S1"
  @tag subject: "verification/FR-009/S1/a-changed-action-with-an-untested-reason"
  test "a changed action with an untested reason passes and is counted" do
    assert {:ok, _} = Fixtures.ensure(:ledger)
    ledger = Fixtures.fx("Ledger")

    result = Lagrange.Examples.Lint.findings([{ledger, :refund}], [])

    assert result.missing == []

    assert result.untested == [
             {ledger_key(:refund), "exercised only through the billing provider's sandbox"}
           ]
  end

  @tag scenario: "verification/FR-009/S2"
  @tag subject: "verification/FR-009/S2/a-changed-action-with-no-examples-and"
  test "a changed action with no examples and no reason fails, naming it" do
    assert {:ok, _} = Fixtures.ensure(:ledger)
    ledger = Fixtures.fx("Ledger")

    result = Lagrange.Examples.Lint.findings([{ledger, :audit}, {ledger, :refund}], [])

    assert result.missing == [ledger_key(:audit)]
  end

  defp tagged_module(stem, tag) do
    name = Fixtures.unique(stem)

    source = """
    defmodule #{name} do
      use ExUnit.Case, register: false

      #{tag}
      test "checks the thing" do
        assert true
      end
    end
    """

    assert {:ok, _} = Fixtures.compile(source)
    Module.concat([name])
  end

  defp overlap_modules do
    key = "fixture/" <> "FR-000/S1"

    {key,
     [
       tagged_module("OverlapA", "@tag scenario: #{inspect(key)}"),
       tagged_module("OverlapB", "@tag scenario: #{inspect(key)}"),
       tagged_module("OverlapC", "")
     ]}
  end

  @tag scenario: "verification/FR-010/S1"
  @tag subject: "verification/FR-010/S1/two-tests-with-one-key-are-reported"
  test "two tests with one key are reported with both tests" do
    {key, [a, b, _c] = all} = overlap_modules()

    assert [{^key, tests}] = Lagrange.Examples.Overlap.duplicates(all)

    assert Enum.sort(tests) ==
             Enum.sort([{a, :"test checks the thing"}, {b, :"test checks the thing"}])
  end

  @tag scenario: "verification/FR-010/S2"
  @tag subject: "verification/FR-010/S2/a-test-with-no-key-is-counted"
  test "a test with no key is counted as unkeyed and never a duplicate" do
    {_key, [_a, _b, c] = all} = overlap_modules()

    assert Lagrange.Examples.Overlap.unkeyed(all) == [{c, :"test checks the thing"}]

    refute Enum.any?(Lagrange.Examples.Overlap.duplicates(all), fn {_key, tests} ->
             Enum.any?(tests, &(elem(&1, 0) == c))
           end)
  end
end
