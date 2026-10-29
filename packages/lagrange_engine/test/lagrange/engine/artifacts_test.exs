defmodule Lagrange.Engine.ArtifactsTest do
  @moduledoc "Artifact types and recording (`engine/FR-399`, `engine/FR-401`, `agents/FR-439`)."
  use ExUnit.Case, async: true

  alias Lagrange.Engine
  alias Lagrange.Engine.ArtifactType
  alias Lagrange.Engine.Artifacts

  defp compile(body) do
    name = "Lagrange.Engine.ArtifactsTest.Probe#{System.unique_integer([:positive])}"

    Code.compile_string("""
    defmodule #{name} do
      use Lagrange.Engine.Flow

      #{body}
    end
    """)
  end

  describe "the type" do
    @tag subject: "Lagrange.Engine.Artifacts#retired"
    test "a retired type's stored row still loads" do
      assert {:ok, :draft} = Ash.Type.cast_stored(ArtifactType, "draft", [])
      assert {:ok, :kept} = Ash.Type.cast_input(ArtifactType, "kept", [])
      assert :draft in ArtifactType.values()
    end

    @tag subject: "Lagrange.Engine.Artifacts#no_atom"
    test "casting an undeclared type's string fails without creating an atom" do
      name = "never_declared_#{System.unique_integer([:positive])}"

      assert {:error, _reason} = Ash.Type.cast_input(ArtifactType, name, [])

      refute match?({:ok, _type}, Ash.Type.cast_stored(ArtifactType, name, []))

      assert_raise ArgumentError, fn -> String.to_existing_atom(name) end
    end
  end

  describe "the declaration" do
    @tag subject: "Lagrange.Engine.Flow#durable_object"
    test "a durable type stored as an object fails compile, naming the type" do
      assert_raise Spark.Error.DslError, ~r/:x/, fn ->
        compile("""
        artifacts do
          artifact :x do
            stored :object
            durable true
          end
        end

        pipeline do
          stage :solo do
            produces [:x]
            next :complete
          end
        end
        """)
      end
    end
  end

  describe "record_produced/3" do
    setup do
      handler = "artifacts-test-#{System.unique_integer([:positive])}"
      parent = self()
      stage_id = Ash.UUID.generate()

      :telemetry.attach_many(
        handler,
        [
          [:lagrange, :engine, :artifact, :recorded],
          [:lagrange, :engine, :artifact, :record_failed]
        ],
        fn event, _measurements, metadata, _config ->
          if metadata.stage_id == stage_id, do: send(parent, {event, metadata.type})
        end,
        nil
      )

      on_exit(fn -> :telemetry.detach(handler) end)
      %{stage_id: stage_id}
    end

    @tag subject: "Lagrange.Engine.Artifacts.record_produced/3#durable"
    test "skips a durable type: no event names it", %{stage_id: stage_id} do
      run = %Engine.Run{
        id: Ash.UUID.generate(),
        tenant_id: Ash.UUID.generate(),
        pipeline: :durable_probe
      }

      stage =
        Map.merge(
          %Engine.Stage{id: stage_id, run_id: run.id, role: :keeper, outcome: :ok},
          %{output: %{"explode" => "kept"}}
        )

      assert :ok = Artifacts.record_produced(run, stage, nil)

      refute_received {[:lagrange, :engine, :artifact, :recorded], :kept}
      refute_received {[:lagrange, :engine, :artifact, :record_failed], :kept}
    end
  end
end
