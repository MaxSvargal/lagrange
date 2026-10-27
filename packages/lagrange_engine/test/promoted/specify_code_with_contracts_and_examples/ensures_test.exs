unless Code.ensure_loaded?(Lagrange.Promoted.SpecifyCodeWithContractsAndExamples.Fixtures),
  do: Code.require_file("fixtures.exs", __DIR__)

defmodule Lagrange.Promoted.SpecifyCodeWithContractsAndExamples.EnsuresTest do
  @moduledoc """
  `verification/FR-004`: a broken `ensures` fails the example in test.
  """
  # Sync: compiles_modules -- compiles fixture modules into the node's one code server
  use Lagrange.Engine.Test.DataCase, async: false

  alias Lagrange.Promoted.SpecifyCodeWithContractsAndExamples.Fixtures

  defp subject, do: "#{inspect(Fixtures.fx("Ledger"))}.withdraw_broken"

  @tag scenario: "verification/FR-004/S1"
  @tag subject: "verification/FR-004/S1/an-example-whose-action-breaks-its-ensures"
  test "an example whose action breaks its ensures fails, naming check and subject" do
    assert {:ok, _} = Fixtures.ensure(:ledger)
    name = Fixtures.unique("BrokenExamples")

    source = """
    defmodule #{name} do
      use Lagrange.Examples, for: {__FX__.Ledger, :withdraw_broken}, register: false

      example :takes_three do
        given ledger: {__FX__.Ledger, balance: 10}
        on :ledger
        input amount: 3
        expect %{balance: 13}
      end
    end
    """

    assert {:ok, _} = Fixtures.compile(source)
    companion = Module.concat([name])
    key = subject() <> "/takes_three"
    test = Fixtures.test_for(companion, key)
    assert test, "the companion holds a test tagged subject: #{key}"

    error =
      Fixtures.with_mode(:assert, fn ->
        catch_error(Fixtures.run_test(companion, test))
      end)

    message = Exception.message(error)
    assert message =~ "balance_dropped?"
    assert message =~ key
  end
end
