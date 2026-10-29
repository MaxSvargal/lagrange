defmodule Lagrange.Engine.Flow.StepRegisterTest do
  @moduledoc "`agents/FR-544`: the register of each flow's step names, and the gate's verdict."
  use ExUnit.Case, async: true

  alias Lagrange.Engine.Flow.StepRegister

  defp compile(name, body) do
    [{module, _binary}] =
      Code.compile_string("""
      defmodule #{inspect(__MODULE__)}.#{name}.Fixture.Flow do
        use Lagrange.Engine.Flow

        conversation(false)
        capacity(holds_tenant_slot?: false)

        flow do
          step :draft, run: Lagrange.Engine.Test.Flows.Bodies.Mark
          #{body}
        end
      end
      """)

    module
  end

  defp rows(module, steps), do: for(step <- steps, do: {inspect(module), step})

  @tag subject: "Lagrange.Engine.Flow.StepRegister#rename-without-was-fails"
  test "a rename without was: fails, naming the flow, the step and both fixes" do
    flow = compile(S1, "step :approve, run: Lagrange.Engine.Test.Flows.Bodies.Mark")

    assert {_rows, [finding]} = StepRegister.check(rows(flow, ~w(draft review)), [flow], [])
    assert finding =~ "Fixture.Flow review"
    assert finding =~ "was: [:review]"
    assert finding =~ "retire :review, resume_at:"
  end

  @tag subject: "Lagrange.Engine.Flow.StepRegister#declared-rename-passes"
  test "a declared rename passes, and the register holds both names" do
    flow =
      compile(S2, "step :approve, run: Lagrange.Engine.Test.Flows.Bodies.Mark, was: [:review]")

    assert {joined, []} = StepRegister.check(rows(flow, ~w(draft review)), [flow], [])
    assert joined == Enum.sort(rows(flow, ~w(approve draft review)))
  end

  @tag subject: "Lagrange.Engine.Flow.StepRegister#retired-flow"
  test "a flow deleted whole fails until a registry retires it" do
    rows = [{"Gone.Flow", "draft"}, {"Gone.Flow", "publish"}]

    assert {^rows, [finding]} = StepRegister.check(rows, [], [])
    assert finding =~ "Gone.Flow is gone"
    assert {^rows, []} = StepRegister.check(rows, [], [Gone.Flow])
  end

  @tag subject: "Lagrange.Engine.Flow.StepRegister#skips-fragments"
  test "a Spark fragment beside a flow is not read as one" do
    flow = compile(S3, "")

    [{fragment, _binary}] =
      Code.compile_string("""
      defmodule #{inspect(__MODULE__)}.S3.Fragment do
        use Spark.Dsl.Fragment, of: Ash.Resource
      end
      """)

    assert StepRegister.flows([fragment, flow]) == [flow]
  end
end
