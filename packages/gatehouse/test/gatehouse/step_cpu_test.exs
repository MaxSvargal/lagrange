defmodule Gatehouse.StepCpuTest do
  @moduledoc """
  `testing/FR-1388`: a `gate_step` event holds `cpu_s`, the CPU seconds of
  the OS processes the step started plus its share of the BEAM's own.
  """
  # protects: testing/FR-1388, a gate step's recorded CPU seconds
  use ExUnit.Case, async: false

  import Gatehouse.GitFixture

  alias Gatehouse.{Catches, Gates, Step}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 60_000

  setup %{tmp_dir: dir} do
    repo!(dir, %{"a.txt" => "a"})
    %{root: dir}
  end

  @busy "yes >/dev/null & a=$!; yes >/dev/null & b=$!; sleep 3; kill $a $b; wait"

  @tag subject: "testing/FR-1388/S1"
  test "a step that starts busy children counts their CPU", %{root: root} do
    step = %Step{
      name: "busy",
      run: fn _ -> System.cmd("sh", ["-c", @busy], stderr_to_stdout: true) end,
      fix: nil
    }

    Catches.record(root, "precommit", Gates.run([step]), env: %{})

    assert [%{"data" => %{"cpu_s" => cpu, "seconds" => seconds}}] = steps(root)
    assert cpu >= 5
    assert seconds < 5
  end

  @tag subject: "testing/FR-1388/S2"
  test "a step that only waits uses almost none", %{root: root} do
    step = %Step{name: "idle", run: fn _ -> System.cmd("sleep", ["3"]) end, fix: nil}
    Catches.record(root, "precommit", Gates.run([step]), env: %{})

    assert [%{"data" => %{"cpu_s" => cpu}}] = steps(root)
    assert cpu < 0.5
  end

  defp steps(root) do
    root
    |> Gatehouse.Events.path()
    |> File.read!()
    |> String.split("\n", trim: true)
    |> Enum.map(&JSON.decode!/1)
    |> Enum.filter(&(&1["kind"] == "gate_step"))
  end
end
