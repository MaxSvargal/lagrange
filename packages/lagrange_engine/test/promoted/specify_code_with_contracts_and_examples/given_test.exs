# Promoted from openspec/changes/specify-code-with-contracts-and-examples/contract/given_test.exs.
# A scenario test stops running the day its change is archived.

unless Code.ensure_loaded?(Lagrange.Promoted.SpecifyCodeWithContractsAndExamples.Fixtures),
  do: Code.require_file("fixtures.exs", __DIR__)

defmodule Lagrange.Promoted.SpecifyCodeWithContractsAndExamples.GivenTest do
  @moduledoc """
  `verification/FR-007`: an example's `at` pins the instant its step reads
  as now.
  """
  # Sync: compiles_modules -- compiles fixture modules into the node's one code server
  use Lagrange.Engine.Test.DataCase, async: false

  alias Lagrange.Promoted.SpecifyCodeWithContractsAndExamples.Fixtures

  defp compile!(subject, examples) do
    name = Fixtures.unique("GivenExamples")

    source = """
    defmodule #{name} do
      use Lagrange.Examples, for: #{subject}, register: false

    #{examples}
    end
    """

    assert {:ok, _} = Fixtures.compile(source)
    Module.concat([name])
  end

  defp run!(companion, key) do
    test = Fixtures.test_for(companion, key)
    assert test, "the companion holds a test tagged subject: #{key}"
    Fixtures.run_test(companion, test)
  end

  @tag scenario: "verification/FR-007/S2"
  test "an example's at pins the instant its step reads as now" do
    assert {:ok, _} = Fixtures.ensure(:flows)

    companion =
      compile!("{__FX__.Flows.Probes, :stamp}", """
        example :pinned do
          at ~U[2026-01-02 03:04:05Z]
          expect %{"now" => ~U[2026-01-02 03:04:05Z]}
        end

        example :misdated do
          at ~U[2026-01-02 03:04:05Z]
          expect %{"now" => ~U[2030-01-01 00:00:00Z]}
        end
      """)

    probes = inspect(Fixtures.fx("Flows.Probes"))

    run!(companion, "#{probes}.stamp/pinned")
    assert_raise ExUnit.AssertionError, fn -> run!(companion, "#{probes}.stamp/misdated") end
  end
end
