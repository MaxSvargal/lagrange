defmodule Mix.Tasks.GatehouseConfigTest do
  # guards: Mix.Tasks.Gatehouse.Config
  use ExUnit.Case, async: true

  alias Gatehouse.Config
  alias Mix.Tasks.Gatehouse.Config, as: Task

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    File.write!(Path.join(dir, ".gatehouse.exs"), ~s([base: "main"]\n))
    Config.put_scoped(:root, dir)
    Config.put_scoped(:env, %{"GATEHOUSE_HEAP_CAP" => "100", "GATEHOUSE_HEAPCAP" => "1"})
  end

  defp printed do
    Task.run([])
    {:messages, messages} = Process.info(self(), :messages)
    for {:mix_shell, :info, [line]} <- messages, do: line
  end

  test "prints the file's keys, each knob with its source, and names an unknown variable" do
    lines = printed()

    assert Enum.any?(lines, &(&1 =~ ~r/^base\s+"main"\s+file/))
    assert Enum.any?(lines, &(&1 =~ ~r/^GATEHOUSE_HEAP_CAP\s+100\s+environment/))
    assert Enum.any?(lines, &(&1 =~ ~r/^GATEHOUSE_DISK_FLOOR\s+\S+\s+default/))

    assert Enum.any?(
             lines,
             &(&1 =~ "GATEHOUSE_HEAPCAP" and &1 =~ "unknown" and &1 =~ "GATEHOUSE_HEAP_CAP")
           )
  end

  test "--json holds the same rows" do
    Task.run(["--json"])
    assert_received {:mix_shell, :info, [json]}
    data = JSON.decode!(json)

    assert %{"key" => "base", "source" => "file"} =
             Enum.find(data["config"], &(&1["key"] == "base"))

    assert %{"value" => "100", "source" => "environment"} =
             Enum.find(data["knobs"], &(&1["name"] == "GATEHOUSE_HEAP_CAP"))

    assert %{"source" => "default"} =
             Enum.find(data["knobs"], &(&1["name"] == "GATEHOUSE_DISK_FLOOR"))

    assert %{"name" => "GATEHOUSE_HEAPCAP", "nearest" => "GATEHOUSE_HEAP_CAP"} =
             Enum.find(data["unknown"], &(&1["name"] == "GATEHOUSE_HEAPCAP"))
  end

  test "a broken .gatehouse.exs still exits normally", %{tmp_dir: dir} do
    File.write!(Path.join(dir, ".gatehouse.exs"), "[nope: 1]\n")
    assert Enum.any?(printed(), &(&1 =~ "nope"))
  end
end
