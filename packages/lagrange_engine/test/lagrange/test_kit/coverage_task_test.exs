defmodule Mix.Tasks.Lagrange.Engine.Test.CoverageTest do
  @moduledoc "`engine/FR-597`: the pipelines the coverage task names reach the formatter."
  # protects: engine/FR-597
  # Sync: named_process -- the formatter owns a named ETS table.
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO
  import LagrangeTestKit.Env, only: [with_env: 1]

  alias Lagrange.Engine.Test.CoverageFormatter
  alias Mix.Tasks.Lagrange.Engine.Test.Coverage

  @tag scenario: "engine/FR-597/S1"
  @tag subject: "engine/FR-597/S1/a-named-pipeline-is-reported"
  test "a pipeline named with --pipeline is reported with its unreached stage say" do
    {env, args} =
      Coverage.plan(["--pipeline", "Lagrange.Engine.Test.EchoPipeline", "--only", "none"])

    assert ["--formatter", "Lagrange.Engine.Test.CoverageFormatter" | _] = args
    assert Enum.take(args, -2) == ["--only", "none"]

    with_env(env)

    output =
      capture_io(fn ->
        {:ok, formatter} = GenServer.start(CoverageFormatter, [])
        GenServer.cast(formatter, {:suite_finished, %{}})
        :ok = GenServer.stop(formatter)
      end)

    assert [line] =
             output
             |> String.split("\n")
             |> Enum.filter(&String.starts_with?(&1, "Lagrange.Engine.Test.EchoPipeline: "))

    assert line =~ ~r/stages: \[[^\]]*:say/
  end
end
