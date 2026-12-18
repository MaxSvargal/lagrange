# protects: coding-loop/FR-10187 a red only outside the task's diff is main's; coding-loop/FR-10188 each main tip is judged once by the static steps
defmodule Lagrange.Loop.MainStaticTest do
  use ExUnit.Case, async: true

  alias Lagrange.Loop.{Git, MainStatic, Runner}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    git!(dir, ["init", "-q", "-b", "main"])
    File.write!(Path.join(dir, "a.ex"), "a")
    git!(dir, ["add", "-A"])
    git!(dir, ["commit", "-q", "-m", "Start"])
    {:ok, root: dir, start: git!(dir, ["rev-parse", "HEAD"])}
  end

  defp red(files),
    do: %{passed: false, findings: Enum.map(files, &%{step: "credo", file: &1, message: "x"})}

  @tag scenario: "coding-loop/FR-10187/S1"
  test "a red whose findings all lie outside the task's diff is red_main", %{root: root} = ctx do
    File.write!(Path.join(root, "mine.ex"), "m")
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "Mine"])
    File.write!(Path.join(root, "new.ex"), "n")
    touched = Git.touched(root, ctx.start)

    assert Enum.sort(touched) == ["mine.ex", "new.ex"]
    assert Runner.outcome(red([".gatehouse.exs", "./a.ex"]), 1, touched) == "red_main"
    assert Runner.outcome(red([".gatehouse.exs", "mine.ex"]), 1, touched) == "red_agent"
    assert Runner.outcome(red([nil]), 1, touched) == "red_agent"
    assert Runner.outcome(red([".gatehouse.exs"]), 1) == "red_agent"
    assert MainStatic.outside([], touched) == nil
  end

  @tag scenario: "coding-loop/FR-10188/S1"
  test "each tip is judged once and a red tip is the main repair's proof", %{root: root} do
    me = self()

    check = fn _root, tip ->
      send(me, {:checked, tip})
      {:error, "credo: lib/a.ex:1 red"}
    end

    tip = git!(root, ["rev-parse", "HEAD"])
    assert MainStatic.tick(root, "main", check) == {:judged, tip, "red"}
    assert MainStatic.tick(root, "main", check) == :known
    assert_received {:checked, ^tip}
    refute_received {:checked, _}
    assert %{sha: ^tip, log: log} = MainStatic.red(root)
    assert log =~ "credo: lib/a.ex:1 red"

    File.write!(Path.join(root, "a.ex"), "fixed")
    git!(root, ["commit", "-q", "-am", "Fix"])
    fixed = git!(root, ["rev-parse", "HEAD"])

    assert MainStatic.tick(root, "main", fn _, _ -> :ok end) == {:judged, fixed, "green"}
    assert MainStatic.red(root) == nil
    assert MainStatic.tick(root, "main", nil) == :off
  end

  defp git!(dir, args) do
    {out, 0} = System.cmd("git", args, cd: dir, stderr_to_stdout: true)
    String.trim(out)
  end
end
