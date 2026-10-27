defmodule Lagrange.Engine.Flow.StepContractTest.Checks do
  @moduledoc false
  def positive?(state, _context), do: state["input"]["n"] > 0
end

defmodule Lagrange.Engine.Flow.StepContractTest do
  @moduledoc "`verification/FR-002`: a step's checks name a remote function, and its outcomes are step results."
  use ExUnit.Case, async: true

  alias Lagrange.Engine.Flow.Info
  alias Lagrange.Engine.Flow.StepContractTest.Checks

  defp compile(options) do
    name = "Lagrange.Engine.Flow.StepContractTest.Probe#{System.unique_integer([:positive])}"

    [{module, _binary}] =
      Code.compile_string("""
      defmodule #{name} do
        use Lagrange.Engine.Flow

        conversation(false)
        capacity(holds_tenant_slot?: false)

        flow do
          step :check_n, run: Lagrange.Engine.Test.Flows.Bodies.Mark, #{options}
        end

        def local(_state, _context), do: true
      end
      """)

    module
  end

  @tag subject: "Lagrange.Engine.Flow.Info#step_fun"
  test "a {module, function} and a remote function reference are kept on the step" do
    module =
      compile(
        "requires: {Lagrange.Engine.Flow.StepContractTest.Checks, :positive?}, " <>
          "invariant: &Lagrange.Engine.Flow.StepContractTest.Checks.positive?/2, " <>
          "outcomes: [:ok, {:error, :refused}], untested: \"a probe\""
      )

    assert {:ok, step} = Info.step(module, :check_n)
    assert step.requires == {Checks, :positive?}
    assert step.invariant == (&Checks.positive?/2)
    assert step.outcomes == [:ok, {:error, :refused}]
  end

  @tag subject: "Lagrange.Engine.Flow#local_reference"
  test "a local function reference refuses the build, naming the step" do
    assert_raise Spark.Error.DslError, ~r/:check_n.*requires/s, fn ->
      compile("requires: &local/2")
    end
  end

  @tag subject: "Lagrange.Engine.Flow#anonymous_fun"
  test "an anonymous function refuses the build, naming the step" do
    assert_raise Spark.Error.DslError, ~r/:check_n.*ensures/s, fn ->
      compile("ensures: fn _result, _state -> true end")
    end
  end

  @tag subject: "Lagrange.Engine.Flow#outcome"
  test "an outcome that is no step result refuses the build" do
    assert_raise Spark.Error.DslError, ~r/:maybe/, fn ->
      compile("outcomes: [:ok, :maybe]")
    end
  end
end
