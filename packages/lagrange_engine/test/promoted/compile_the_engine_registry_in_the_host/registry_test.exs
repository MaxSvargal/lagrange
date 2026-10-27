defmodule Lagrange.Promoted.CompileTheEngineRegistryInTheHost.RegistryTest do
  @moduledoc """
  Promoted out of the archived change compile-the-engine-registry-in-the-host.

  `engine/FR-475/S1` -- a registry error refuses the host's build.
  `engine/FR-475/S2` -- the engine reads no pipeline at compile time.
  `engine/FR-475/S3` -- the vocabularies are the configured registry's.
  """
  use ExUnit.Case, async: true

  @tag subject: "Lagrange.Engine.Role/vocabulary-types-list-configured-registry"
  test "the vocabulary types list the configured registry's values" do
    registry = Application.fetch_env!(:lagrange_engine, Lagrange.Engine)[:pipelines]
    assert is_atom(registry) and registry != Lagrange.Engine.Pipelines

    atoms =
      &Enum.map(&1, fn
        {value, _} -> value
        value -> value
      end)

    for {type, read} <- [
          {Lagrange.Engine.Role, :role_values},
          {Lagrange.Engine.Pass, :pass_values},
          {Lagrange.Engine.GateKind, :gate_values},
          {Lagrange.Engine.TerminalCause, :cause_values},
          {Lagrange.Engine.ArtifactType, :artifact_values},
          {Lagrange.Engine.PipelineName, :stored_names}
        ] do
      assert type.values() == atoms.(apply(registry, read, [])), inspect(type)
    end

    assert {:ok, :coder} = Ash.Type.cast_stored(Lagrange.Engine.Role, "coder")
    assert {:ok, "coder"} = Ash.Type.dump_to_native(Lagrange.Engine.Role, :coder)
  end

  @tag subject: "Lagrange.Engine.Registry/two-pipelines-with-one-name"
  test "two pipelines with one name refuse the registry module" do
    source = """
    defmodule Axonn.Promoted.DuplicateRegistry do
      use Lagrange.Engine.Registry,
        default: Lagrange.Engine.Test.EchoPipeline,
        pipelines: [Lagrange.Engine.Test.EchoPipeline, Lagrange.Engine.Test.EchoPipeline],
        retired: []
    end
    """

    error = assert_raise ArgumentError, fn -> Code.compile_string(source) end
    assert error.message =~ "pipeline_name"
  end
end
