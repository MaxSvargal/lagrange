defmodule Lagrange.Engine.RegistryTest do
  @moduledoc "`engine/FR-475`: a registry error refuses the module that registers the pipelines."
  use ExUnit.Case, async: true

  alias Lagrange.Engine.Test.{AskPipeline, EchoPipeline}

  defp compile(opts) do
    name = "Lagrange.Engine.RegistryTest.Probe#{System.unique_integer([:positive])}"

    Code.compile_string("""
    defmodule #{name} do
      use Lagrange.Engine.Registry, #{inspect(opts)}
    end
    """)
  end

  @tag subject: "Lagrange.Engine.Pipelines#unlisted_default"
  test "a default the list does not hold refuses the registry" do
    error =
      assert_raise ArgumentError, fn ->
        compile(default: AskPipeline, pipelines: [EchoPipeline], retired: [])
      end

    assert error.message =~ ":pipelines does not list"
  end

  @tag subject: "Lagrange.Engine.Pipelines#retired_registered"
  test "a retired name still registered refuses the registry" do
    error =
      assert_raise ArgumentError, fn ->
        compile(default: EchoPipeline, pipelines: [EchoPipeline], retired: [echo: :echo])
      end

    assert error.message =~ "is still registered"
  end

  @tag subject: "Lagrange.Engine.Pipelines#successor_missing"
  test "a retired name whose successor is not registered refuses the registry" do
    error =
      assert_raise ArgumentError, fn ->
        compile(default: EchoPipeline, pipelines: [EchoPipeline], retired: [echo_v0: :nope])
      end

    assert error.message =~ "which is not registered"
  end

  # guards: engine/FR-562 - two flows resolving to one pipeline name name
  # both modules in the registry's error.
  @tag subject: "Lagrange.Engine.Pipelines#duplicate_name"
  test "two flows resolving to one pipeline_name refuse the registry, naming both modules" do
    prefix = "Lagrange.Engine.RegistryTest.Dup#{System.unique_integer([:positive])}"

    [a, b] =
      for space <- ["A", "B"] do
        [{module, _binary}] =
          Code.compile_string("""
          defmodule #{prefix}.#{space}.Capture do
            use Lagrange.Engine.Flow

            flow do
              step :fetch, run: Lagrange.Engine.Test.Flows.Bodies.Mark
            end
          end
          """)

        module
      end

    error =
      assert_raise ArgumentError, fn ->
        compile(default: a, pipelines: [a, b], retired: [])
      end

    assert error.message =~ inspect(a)
    assert error.message =~ inspect(b)
    assert error.message =~ ":capture"
  end

  @tag subject: "Lagrange.Engine.Pipelines#sound"
  test "a sound registry answers its tables" do
    [{module, _}] = compile(default: EchoPipeline, pipelines: [EchoPipeline], retired: [])

    assert module.names() == [:echo]
    assert module.default_name() == :echo
    assert :shout in Keyword.keys(module.role_values())
  end
end
