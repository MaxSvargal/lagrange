defmodule Mix.Tasks.GatehouseStepFilesTest do
  @moduledoc """
  `testing/FR-1422`: `mix gatehouse.step NAME --files F1,F2` runs a suites
  step over exactly those files and refuses any other step, naming it.
  """
  # protects: testing/FR-1422, a --files rerun that runs a step that is not a suites step
  use ExUnit.Case, async: true

  alias Gatehouse.{Step, StepRun}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defmodule Gate do
    @moduledoc false
    @behaviour Gatehouse.Gate

    def steps(_gate) do
      [
        %Step{name: "format", run: &ran("format", &1), fix: nil},
        %Step{
          name: "test.affected",
          run: &ran("test.affected", &1),
          fix: nil,
          command: "gatehouse.affected --since-base"
        },
        %Step{name: "affected", run: &ran("affected", &1), fix: nil, suites: true}
      ]
    end

    defp ran(name, argv) do
      send(:persistent_term.get(__MODULE__), {:ran, name, argv})
      :ok
    end
  end

  setup %{tmp_dir: dir} do
    File.write!(Path.join(dir, ".gatehouse.exs"), "[gates: #{inspect(Gate)}]")
    :persistent_term.put(Gate, self())
    on_exit(fn -> :persistent_term.erase(Gate) end)
    :ok
  end

  test "--files is refused for a step that is not a suites step", %{tmp_dir: dir} do
    assert_raise Mix.Error, ~r/format is not a suites step/, fn ->
      StepRun.main(["format", "--files", "test/a_test.exs"], dir)
    end

    refute_received {:ran, "format", _argv}
  end

  test "--files gives a suites step exactly those files", %{tmp_dir: dir} do
    assert StepRun.main(["affected", "--files", "test/a_test.exs,test/b_test.exs"], dir) == 0
    assert_received {:ran, "affected", ["--files", "test/a_test.exs,test/b_test.exs"]}
  end

  test "--files gives the selecting step exactly those files", %{tmp_dir: dir} do
    assert StepRun.main(["test.affected", "--files", "test/a_test.exs"], dir) == 0
    assert_received {:ran, "test.affected", ["--files", "test/a_test.exs"]}
  end
end
