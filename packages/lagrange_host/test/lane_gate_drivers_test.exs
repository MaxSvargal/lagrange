defmodule LagrangeHost.LaneGateDriversTest do
  # protects: coding-loop/FR-2692 -- every lane-gate seat clone merges with the drivers `mix setup` registers.
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @tasks Path.expand("../priv/ansible/roles/loop_host/tasks/lane_gate.yml", __DIR__)
  @name "The merge drivers, registered in every lane-gate clone as the account"

  defp script do
    @tasks
    |> YamlElixir.read_from_file!()
    |> Enum.find(&(&1["name"] == @name))
    |> get_in(["vars", "lagrange_lane_gate_drivers_sh"])
  end

  defp git!(dir, args) do
    {out, 0} = System.cmd("git", ["-C", dir | args], stderr_to_stdout: true)
    String.trim(out)
  end

  defp clone(dir, name) do
    path = Path.join(dir, name)
    File.mkdir_p!(path)
    git!(path, ~w(init -q))
    path
  end

  defp run(dir, held, clones) do
    stub = Path.join(dir, "mix")

    File.write!(stub, """
    #!/bin/sh
    git config merge.tasks.driver "elixir deps/gatehouse/priv/tasks_merge.exs %O %A %B %P %L"
    git config merge.po.driver "elixir deps/gatehouse/priv/po_merge.exs %O %A %B %P %L"
    """)

    File.chmod!(stub, 0o755)
    System.cmd("sh", ["-c", script(), "sh" | [hd(clones), stub, held | tl(clones)]])
  end

  @tag scenario: "coding-loop/FR-2692/S2"
  test "each seat clone gets the first clone's merge drivers", %{tmp_dir: dir} do
    [first, second, third] = for n <- ~w(seat seat-2 seat-3), do: clone(dir, n)
    File.write!(Path.join(first, "mix.exs"), "")
    git!(first, ~w(add mix.exs))

    assert {out, 0} = run(dir, Path.join(dir, "no-holder"), [first, second, third])
    assert out =~ "#{second}: merge.tasks.driver"

    for clone <- [first, second, third] do
      assert git!(clone, ~w(config --get merge.tasks.driver)) =~ "tasks_merge.exs %O %A %B %P %L"
      assert git!(clone, ~w(config --get merge.po.driver)) =~ "po_merge.exs"
    end

    assert {"", 0} = run(dir, Path.join(dir, "no-holder"), [first, second, third])
  end

  @tag scenario: "coding-loop/FR-2692/S2"
  test "a held first seat is left to its run", %{tmp_dir: dir} do
    [first, second] = for n <- ~w(seat seat-2), do: clone(dir, n)
    File.write!(Path.join(first, "mix.exs"), "")
    git!(first, ~w(add mix.exs))
    held = Path.join(dir, "held.lock")
    File.mkdir_p!(held)

    assert {"", 0} = run(dir, held, [first, second])
    assert {_, 1} = System.cmd("git", ["-C", second, "config", "--get", "merge.tasks.driver"])
  end
end
