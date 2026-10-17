defmodule Axonn.Engine.ArtifactsTest do
  @moduledoc "Artifact types and recording (`agents/FR-399`, `agents/FR-401`, `agents/FR-439`)."
  use ExUnit.Case, async: true

  alias Axonn.Engine
  alias Axonn.Engine.ArtifactType
  alias Axonn.Engine.Artifacts

  defp compile(body) do
    name = "Axonn.Engine.ArtifactsTest.Probe#{System.unique_integer([:positive])}"

    Code.compile_string("""
    defmodule #{name} do
      use Axonn.Engine.Pipeline.Dsl

      #{body}
    end
    """)
  end

  describe "the type" do
    @tag subject: "Axonn.Engine.ArtifactType.cast_stored/2#retired"
    test "a retired type's stored row still loads" do
      assert {:ok, :draft} = Ash.Type.cast_stored(ArtifactType, "draft", [])
      assert {:ok, :kept} = Ash.Type.cast_input(ArtifactType, "kept", [])
      assert {:error, _} = Ash.Type.cast_input(ArtifactType, "draft", [])
    end

    @tag subject: "Axonn.Engine.ArtifactType.cast_input/2#no_atom"
    test "casting an undeclared type's string fails without creating an atom" do
      Ash.Type.cast_input(ArtifactType, "warm_up_#{System.unique_integer([:positive])}", [])
      Ash.Type.cast_stored(ArtifactType, "warm_up_#{System.unique_integer([:positive])}", [])
      name = "never_declared_#{System.unique_integer([:positive])}"
      before = :erlang.system_info(:atom_count)

      assert {:error, _reason} = Ash.Type.cast_input(ArtifactType, name, [])

      refute match?({:ok, _type}, Ash.Type.cast_stored(ArtifactType, name, []))

      assert :erlang.system_info(:atom_count) == before
    end
  end

  describe "the declaration" do
    @tag subject: "Axonn.Engine.Pipeline.Dsl#durable_object"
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
        [[:axonn, :engine, :artifact, :recorded], [:axonn, :engine, :artifact, :record_failed]],
        fn event, _measurements, metadata, _config ->
          if metadata.stage_id == stage_id, do: send(parent, {event, metadata.type})
        end,
        nil
      )

      on_exit(fn -> :telemetry.detach(handler) end)
      %{stage_id: stage_id}
    end

    @tag subject: "Axonn.Engine.Artifacts.record_produced/3#durable"
    test "skips a durable type: no event names it", %{stage_id: stage_id} do
      run = %Engine.Run{
        id: Ash.UUID.generate(),
        tenant_id: Ash.UUID.generate(),
        pipeline: :durable_probe
      }

      stage = %Engine.Stage{
        id: stage_id,
        run_id: run.id,
        role: :keeper,
        outcome: :ok,
        output: %{"explode" => "kept"}
      }

      assert :ok = Artifacts.record_produced(run, stage, nil)

      refute_received {[:axonn, :engine, :artifact, :recorded], :kept}
      refute_received {[:axonn, :engine, :artifact, :record_failed], :kept}
    end
  end
end
