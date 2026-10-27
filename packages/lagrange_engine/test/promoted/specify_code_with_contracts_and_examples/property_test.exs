unless Code.ensure_loaded?(Lagrange.Promoted.SpecifyCodeWithContractsAndExamples.Fixtures),
  do: Code.require_file("fixtures.exs", __DIR__)

defmodule Lagrange.Promoted.SpecifyCodeWithContractsAndExamples.PropertyTest do
  @moduledoc """
  `verification/FR-008`: a companion property draws only inputs the
  step's `requires` accepts, and a generator with no accepted input fails.
  """
  # Sync: compiles_modules -- compiles fixture modules into the node's one code server
  use Lagrange.Engine.Test.DataCase, async: false

  alias Lagrange.Promoted.SpecifyCodeWithContractsAndExamples.Fixtures

  @tag scenario: "verification/FR-008/S1"
  @tag subject: "verification/FR-008/S1/a-property-over-generated-integers-runs-the"
  test "a property over generated integers runs the step only on a positive n" do
    assert {:ok, _} = Fixtures.ensure(:flows)
    name = Fixtures.unique("HalveExamples")

    source = """
    defmodule #{name} do
      use Lagrange.Examples, for: {__FX__.Flows.Probes, :halve}, register: false

      property "halves" do
        check all input <- inputs(StreamData.map(StreamData.integer(-50..50), &%{"n" => &1})) do
          assert {:ok, %{"half" => _}} = exercise(input)
        end
      end

      property "starves" do
        check all input <- inputs(StreamData.constant(%{"n" => -1})) do
          exercise(input)
        end
      end
    end
    """

    assert {:ok, _} = Fixtures.compile(source)
    companion = Module.concat([name])

    parent = self()
    handler = "contract-halve-#{System.unique_integer([:positive])}"

    :telemetry.attach(
      handler,
      [:contract_verification, :halve],
      fn _, _, %{n: n}, _ -> send(parent, {:halved, n}) end,
      nil
    )

    on_exit(fn -> :telemetry.detach(handler) end)

    tests = companion.__ex_unit__().tests
    halves = Enum.find(tests, &(&1.name == :"property halves"))
    starves = Enum.find(tests, &(&1.name == :"property starves"))
    assert halves && starves, "the companion holds both properties"

    Fixtures.run_test(companion, halves)

    seen = drain([])
    assert seen != [], "the step's body ran at least once"
    assert Enum.all?(seen, &(&1 > 0)), "the body ran on #{inspect(Enum.reject(seen, &(&1 > 0)))}"

    assert catch_error(Fixtures.run_test(companion, starves))
    assert drain([]) == []
  end

  defp drain(acc) do
    receive do
      {:halved, n} -> drain([n | acc])
    after
      0 -> acc
    end
  end
end
