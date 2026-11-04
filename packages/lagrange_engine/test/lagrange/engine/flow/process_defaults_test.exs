defmodule Lagrange.Engine.Flow.ProcessDefaultsTest do
  @moduledoc "`engine/FR-562`: a flow with no model step takes process defaults."
  # protects: engine/FR-562 - a model-free flow compiles with no conversation,
  # no tenant slot and a pipeline name from its module; a model step keeps
  # the agent defaults; an explicit option wins.
  use ExUnit.Case, async: true

  alias Lagrange.Engine.Pipeline.Info

  defp compile(name, preamble, body) do
    module =
      "Lagrange.Engine.Flow.ProcessDefaultsTest.P#{System.unique_integer([:positive])}.#{name}"

    [{module, _binary}] =
      Code.compile_string("""
      defmodule #{module} do
        use Lagrange.Engine.Flow

        #{preamble}

        flow do
          #{body}
        end
      end
      """)

    module
  end

  @tag subject: "Lagrange.Engine.Flow#process-defaults"
  test "engine/FR-562/S1: a model-free flow needs no agent options" do
    module =
      compile("ReferenceCapture", "", "step :fetch, run: Lagrange.Engine.Test.Flows.Bodies.Mark")

    refute Info.conversation?(module)
    refute Info.capacity(module).holds_tenant_slot?
    assert Info.pipeline_name(module) == :reference_capture
  end

  @tag subject: "Lagrange.Engine.Flow#process-defaults"
  test "engine/FR-562/S2: a flow with a model step keeps the conversation" do
    module = compile("Drafting", "pipeline_name(:drafting_s2)", "step :draft, executor: :model")

    assert Info.conversation?(module)
    assert Info.capacity(module).holds_tenant_slot?
    assert Info.pipeline_name(module) == :drafting_s2
  end

  @tag subject: "Lagrange.Engine.Flow#process-defaults"
  test "engine/FR-562/S3: an explicit option wins" do
    module =
      compile(
        "Chatty",
        "conversation(true)\ncapacity(holds_tenant_slot?: true)\npipeline_name(:chatty_s3)",
        "step :fetch, run: Lagrange.Engine.Test.Flows.Bodies.Mark"
      )

    assert Info.conversation?(module)
    assert Info.capacity(module).holds_tenant_slot?
    assert Info.pipeline_name(module) == :chatty_s3
  end
end
