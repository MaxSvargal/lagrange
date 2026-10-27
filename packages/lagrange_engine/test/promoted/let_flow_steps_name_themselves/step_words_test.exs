defmodule Lagrange.Promoted.LetFlowStepsNameThemselves.StepWordsTest do
  @moduledoc """
  Promoted out of the archived change let-flow-steps-name-themselves.

  `agents/FR-473/S1` -- a step's words reach the run's roles.
  `agents/FR-473/S2` -- a step with no label is shown in words.
  `agents/FR-473/S3` -- words in both places refuse the build.
  `agents/FR-473/S4` -- domain verification keeps its words.
  """
  use ExUnit.Case, async: true

  alias Lagrange.Engine.Pipeline.Info

  defp compile(body) do
    name = "Axonn.Promoted.LetFlowStepsNameThemselves.Probe#{System.unique_integer([:positive])}"

    [{module, _binary}] =
      Code.compile_string("""
      defmodule #{name} do
        use Lagrange.Engine.Flow

        pipeline_name(:"probe_#{System.unique_integer([:positive])}")
        conversation(false)

        #{body}
      end
      """)

    module
  end

  defp role(module, name), do: Enum.find(Info.all_roles(module), &(&1.name == name))

  @tag subject: "Lagrange.Engine.Pipeline.Info/step-words-reach-run-roles"
  test "a step's words reach the run's roles" do
    probe =
      compile("""
      flow do
        step(:check, run: Lagrange.Engine.Test.Flows.Bodies.Mark, label: "Checking", description: "Looks once.")
      end
      """)

    role = role(probe, :check)
    assert role.label == "Checking"
    assert role.description == "Looks once."
    assert role.not_implemented == nil
  end

  @tag subject: "Lagrange.Engine.Pipeline.Info/step-with-no-label-is"
  test "a step with no label is shown in words" do
    probe =
      compile("""
      flow do
        step(:send_receipt, run: Lagrange.Engine.Test.Flows.Bodies.Mark)
      end
      """)

    assert role(probe, :send_receipt).label == "Send receipt"
  end

  @tag subject: "Lagrange.Engine.Pipeline.Info/words-in-both-places-refuse"
  test "words in both places refuse the build" do
    error =
      assert_raise Spark.Error.DslError, fn ->
        compile("""
        roles do
          role(:check, label: "Checking", not_implemented: "a probe")
        end

        flow do
          step(:check, run: Lagrange.Engine.Test.Flows.Bodies.Mark, label: "Checking")
        end
        """)
      end

    assert Exception.message(error) =~ "check"
  end
end
