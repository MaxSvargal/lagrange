defmodule Axonn.Promoted.CompileTheEngineRegistryInTheHost.RegistryTest do
  @moduledoc """
  Promoted out of the archived change compile-the-engine-registry-in-the-host.

  `agents/FR-475/S1` -- a registry error refuses the host's build.
  `agents/FR-475/S2` -- the engine reads no pipeline at compile time.
  `agents/FR-475/S3` -- the vocabularies are the configured registry's.
  """
  use ExUnit.Case, async: true

  @tag subject: "Axonn.Engine.Role/vocabulary-types-list-configured-registry"
  test "the vocabulary types list the configured registry's values" do
    registry = Application.fetch_env!(:axonn_engine, Axonn.Engine)[:pipelines]
    assert is_atom(registry) and registry != Axonn.Engine.Pipelines

    atoms =
      &Enum.map(&1, fn
        {value, _} -> value
        value -> value
      end)

    for {type, read} <- [
          {Axonn.Engine.Role, :role_values},
          {Axonn.Engine.Pass, :pass_values},
          {Axonn.Engine.GateKind, :gate_values},
          {Axonn.Engine.TerminalCause, :cause_values},
          {Axonn.Engine.ArtifactType, :artifact_values},
          {Axonn.Engine.PipelineName, :stored_names}
        ] do
      assert type.values() == atoms.(apply(registry, read, [])), inspect(type)
    end

    assert {:ok, :coder} = Ash.Type.cast_stored(Axonn.Engine.Role, "coder")
    assert {:ok, "coder"} = Ash.Type.dump_to_native(Axonn.Engine.Role, :coder)
  end

  @tag subject: "Axonn.Engine.Registry/two-pipelines-with-one-name"
  test "two pipelines with one name refuse the registry module" do
    source = """
    defmodule Axonn.Promoted.DuplicateRegistry do
      use Axonn.Engine.Registry,
        default: Axonn.Engine.Test.EchoPipeline,
        pipelines: [Axonn.Engine.Test.EchoPipeline, Axonn.Engine.Test.EchoPipeline],
        retired: []
    end
    """

    error = assert_raise ArgumentError, fn -> Code.compile_string(source) end
    assert error.message =~ "pipeline_name"
  end
end
