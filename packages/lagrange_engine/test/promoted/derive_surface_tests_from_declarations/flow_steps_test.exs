defmodule Lagrange.Promoted.DeriveSurfaceTestsFromDeclarations.FlowStepsTest do
  @moduledoc """
  `verification/FR-035/S1` -- an example on a parent flow drives it with
  `steps`, its child flow running through the engine, to the parent's
  outcome.
  `verification/FR-035/S2` -- a `steps` example whose outcome is not
  reached fails, naming the example, its last step and the run's state.

  The flows are `Lagrange.Engine.Test.Flows.Parent` and `Child`: the child
  waits on `:release`, then the parent runs `:after_child`.
  """
  # Sync: compiles_modules -- compiles fixture modules into the node's one code server
  use Lagrange.Engine.Test.DataCase, async: false

  defp companion(body) do
    name =
      "Axonn.Promoted.DeriveSurfaceTestsFromDeclarations.FX.ParentExamples" <>
        "#{System.unique_integer([:positive])}"

    [{module, _binary}] =
      Code.compile_string("""
      defmodule #{name} do
        use Lagrange.Examples, for: Lagrange.Engine.Test.Flows.Parent, register: false

      #{body}
      end
      """)

    assert [test] = module.__ex_unit__().tests
    {module, test}
  end

  defp run_test(module, %{name: name}),
    do: apply(module, name, [%{module: module, test: name}])

  @tag scenario: "verification/FR-035/S1"
  @tag subject: "verification/FR-035/S1/releasing-the-child-completes-the-parent-through"
  test "releasing the child completes the parent through its after_child step" do
    {module, test} =
      companion("""
        example :child_released do
          steps start: %{}, signal: {:child, :release, %{}}
          outcome :completed
          expect roles: [:child, :after_child]
        end
      """)

    run_test(module, test)
  end

  @tag scenario: "verification/FR-035/S2"
  @tag subject: "verification/FR-035/S2/a-parent-left-waiting-on-its-child"
  test "a parent left waiting on its child fails, naming the step and the state" do
    {module, test} =
      companion("""
        example :never_released do
          steps start: %{}, tick: 60_000
          outcome :completed
        end
      """)

    error = assert_raise ExUnit.AssertionError, fn -> run_test(module, test) end

    assert error.message =~ "never_released"
    assert error.message =~ "tick"
    assert error.message =~ "waiting"
  end
end
