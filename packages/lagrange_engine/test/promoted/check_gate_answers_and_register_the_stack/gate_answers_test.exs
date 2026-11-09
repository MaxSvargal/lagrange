# Promoted from openspec/changes/check-gate-answers-and-register-the-stack/contract/gate_answers_test.exs.
# Promoted out of the change at archive; the original stops running with it.

defmodule Lagrange.Promoted.CheckGateAnswersAndRegisterTheStack.GateAnswersTest do
  @moduledoc """
  `testing/FR-034/S1`, `S2`, `S4` -- the literal answers a test gives a gate,
  read by `Lagrange.Engine.GateAnswers` over source files.

  Promoted out of `check-gate-answers-and-register-the-stack` at archive.
  """
  use ExUnit.Case, async: true

  @moduletag slow: "compiles a pipeline and a test case at run time"

  @root Path.expand("../../../../..", __DIR__)

  @pipeline """
  defmodule Contract.ReviewPipeline do
    use Lagrange.Engine.Flow

    pipeline_name(:review)

    routes do
      route(:review, start: :draft)
    end

    gates do
      gate :review do
        label("Review")
        action(:approve, label: "Approve", style: :primary)
        action(:revise, label: "Revise", inputs: [], effect: {:reruns, :draft})
      end
    end
  end
  """

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    pipeline = put(dir, "review_pipeline.ex", @pipeline)
    %{dir: dir, index: Lagrange.Engine.GateAnswers.index([pipeline])}
  end

  defp put(dir, name, body) do
    path = Path.join(dir, name)
    File.write!(path, body)
    path
  end

  defp answering(answer) do
    """
    defmodule Contract.ReviewTest do
      use Lagrange.Engine.Test.Case, async: true

      alias Contract.ReviewPipeline

      test "the review is answered", %{scope: scope} do
        parked = run(ReviewPipeline, "draft it", scope: scope)
        #{answer}
      end
    end
    """
  end

  describe "testing/FR-034/S1" do
    @tag subject: "Lagrange.Engine.GateAnswers/gate-answers-an-action-the-bound-pipeline-s-gate"
    test "an action the bound pipeline's gate does not declare is named", ctx do
      test = put(ctx.dir, "review_test.exs", answering("answer(parked, :build)"))

      assert [finding] = Lagrange.Engine.GateAnswers.findings([test], index: ctx.index)
      assert finding.file == test
      assert finding.line == 8
      assert finding.detail =~ ":build"
      assert finding.detail =~ ":approve"
      assert finding.detail =~ ":revise"
    end
  end

  describe "testing/FR-034/S2" do
    @tag subject: "Lagrange.Engine.GateAnswers/gate-answers-an-answer-marked-as-meant-to-be"
    test "an answer marked as meant to be refused passes", ctx do
      test =
        put(ctx.dir, "refused_test.exs", answering("answer(parked, :bogus, refuses: true)"))

      assert Lagrange.Engine.GateAnswers.findings([test], index: ctx.index) == []

      declared = put(ctx.dir, "declared_test.exs", answering("answer(parked, :revise)"))
      assert Lagrange.Engine.GateAnswers.findings([declared], index: ctx.index) == []
    end
  end

  describe "testing/FR-034/S4" do
    @tag subject: "Lagrange.Engine.GateAnswers/gate-answers-every-gates-decide-in-test-code-is"
    test "every Gates.decide in test code is in the engine's gate tests or a kit" do
      roots = "{apps,packages}/*"
      calls = Lagrange.Engine.GateAnswers.decide_calls(@root, roots)
      assert Enum.any?(calls, &String.ends_with?(&1.file, "engine/gates_test.exs"))

      strays = Enum.reject(calls, &Lagrange.Engine.GateAnswers.decide_allowed?(&1.file))
      assert strays == [], Enum.map_join(strays, "\n", &"#{&1.file}:#{&1.line}")
    end
  end
end

defmodule Lagrange.Promoted.CheckGateAnswersAndRegisterTheStack.RuntimeAnswerTest do
  @moduledoc """
  `testing/FR-034/S3` -- the kit's `answer/2,3` checks a computed action
  against the parked gate before the engine decides.

  Promoted out of `check-gate-answers-and-register-the-stack` at archive.
  """
  use Lagrange.Engine.Test.DataCase, async: true

  alias Lagrange.Engine.Test.EchoPipeline
  alias Lagrange.Engine.Test.Report

  @moduletag given: [:tenant, scope: :platform_admin]

  describe "testing/FR-034/S3" do
    @tag subject:
           "Lagrange.Engine.GateAnswers/gate-answers-an-undeclared-action-in-a-variable-fails"
    test "an undeclared action in a variable fails before the engine decides", %{scope: scope} do
      parked = Lagrange.Engine.Test.run(EchoPipeline, "say it", scope: scope)
      action = String.to_existing_atom("build")

      error = assert_raise ArgumentError, fn -> Lagrange.Engine.Test.answer(parked, action) end
      assert error.message =~ ":build"
      assert error.message =~ ":approve"

      assert Report.read(parked.run.id, scope).gate.state == :open
    end
  end
end
