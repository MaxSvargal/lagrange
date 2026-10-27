defmodule Lagrange.Engine.Flow.ResolveTest do
  @moduledoc "`agents/FR-543`: a flow resolves a step by its name, a former name or a retirement."
  use ExUnit.Case, async: true

  alias Lagrange.Engine.Flow.Info
  alias Lagrange.Engine.Pipeline.Info, as: PipelineInfo

  defp compile(body) do
    name = "Lagrange.Engine.Flow.ResolveTest.Probe#{System.unique_integer([:positive])}"

    [{module, _binary}] =
      Code.compile_string("""
      defmodule #{name} do
        use Lagrange.Engine.Flow

        conversation(false)
        capacity(holds_tenant_slot?: false)

        flow do
          #{body}
        end
      end
      """)

    module
  end

  @versioned """
  step :draft, run: Lagrange.Engine.Test.Flows.Bodies.Mark
  step :approve, run: Lagrange.Engine.Test.Flows.Bodies.Mark, was: [:review, :check]
  step :publish, run: Lagrange.Engine.Test.Flows.Bodies.Mark
  retire :enrich, resume_at: :publish
  """

  @tag subject: "Lagrange.Engine.Flow.Info#resolve"
  test "a current name, a was: name and a retired name each resolve, and an unknown one does not" do
    module = compile(@versioned)

    assert {:step, %{name: :draft}} = Info.resolve(module, :draft)
    assert {:step, %{name: :approve}} = Info.resolve(module, :review)
    assert {:step, %{name: :approve}} = Info.resolve(module, :check)
    assert {:resume_at, %{name: :publish}} = Info.resolve(module, :enrich)
    assert :error = Info.resolve(module, :gone)
    assert Enum.map(Info.steps(module), & &1.name) == [:draft, :approve, :publish]
  end

  @tag subject: "Lagrange.Engine.Flow#former-names-retired-stages"
  test "every former name is a retired stage reading as its step, so stored rows keep their role" do
    retired = Map.new(PipelineInfo.retired_stages(compile(@versioned)), &{&1.name, &1.reads_as})

    assert retired == %{review: :approve, check: :approve, enrich: :publish}
  end

  @tag subject: "Lagrange.Engine.Flow#duplicate-was"
  test "a former name two steps claim refuses the build, naming both" do
    assert_raise Spark.Error.DslError, ~r/:review.*step :a and step :b/s, fn ->
      compile("""
      step :a, run: Lagrange.Engine.Test.Flows.Bodies.Mark, was: [:review]
      step :b, run: Lagrange.Engine.Test.Flows.Bodies.Mark, was: [:review]
      """)
    end
  end

  @tag subject: "Lagrange.Engine.Flow#retire-current"
  test "retiring a current step or resuming at no step refuses the build" do
    assert_raise Spark.Error.DslError, ~r/retire :a names :a, a current step/, fn ->
      compile("""
      step :a, run: Lagrange.Engine.Test.Flows.Bodies.Mark
      retire :a, resume_at: :a
      """)
    end

    assert_raise Spark.Error.DslError, ~r/resumes at :nowhere/, fn ->
      compile("""
      step :a, run: Lagrange.Engine.Test.Flows.Bodies.Mark
      retire :old, resume_at: :nowhere
      """)
    end
  end
end
