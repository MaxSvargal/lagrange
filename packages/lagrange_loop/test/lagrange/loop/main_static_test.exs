# protects: coding-loop/FR-10187 a red only outside the task's diff is main's; coding-loop/FR-10188 each main tip is judged once by the static steps, off the watch tick; coding-loop/FR-12297 static steps the host stopped judge no tip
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
  test "each tip is judged once off the tick and a red tip is the main repair's proof",
       %{root: root} do
    me = self()

    check = fn _root, tip ->
      send(me, {:checking, tip, self()})

      receive do
        {:verdict, verdict} -> verdict
      end
    end

    tip = git!(root, ["rev-parse", "HEAD"])
    assert tick(root, check) == {:started, tip}
    assert_receive {:checking, ^tip, run}
    assert tick(root, check) == :running
    assert MainStatic.judged(root) == nil

    send(run, {:verdict, {:error, "credo: lib/a.ex:1 red"}})
    assert %{sha: ^tip, log: log} = settled(root, tip)
    assert log =~ "credo: lib/a.ex:1 red"
    assert MainStatic.red(root).sha == tip
    assert tick(root, check) == :known
    refute_received {:checking, _, _}

    File.write!(Path.join(root, "a.ex"), "fixed")
    git!(root, ["commit", "-q", "-am", "Fix"])
    fixed = git!(root, ["rev-parse", "HEAD"])
    assert tick(root, check) == {:started, fixed}
    assert_receive {:checking, ^fixed, run}

    File.write!(Path.join(root, "b.ex"), "b")
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "Next"])
    next = git!(root, ["rev-parse", "HEAD"])
    assert tick(root, check) == :running
    refute_received {:checking, ^next, _}

    send(run, {:verdict, :ok})
    assert %{status: "green"} = settled(root, fixed)
    assert tick(root, check) == {:started, next}
    assert_receive {:checking, ^next, run}
    send(run, {:verdict, :ok})
    assert %{status: "green"} = settled(root, next)
    assert MainStatic.red(root) == nil
    assert MainStatic.tick(root, "main", nil) == :off
  end

  @tag scenario: "coding-loop/FR-12297/S1"
  test "static steps the host stopped judge nothing, so the tip is judged again", %{root: root} do
    File.write!(Path.join(root, "mix.exs"), "%{}")
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "Project"])
    tip = git!(root, ["rev-parse", "HEAD"])
    mix = Path.join(root, "mix")

    check = fn root, tip ->
      Gatehouse.Config.with_scoped(:mix, mix, fn -> MainStatic.check(root, tip) end)
    end

    for status <- [75, 124, 137] do
      File.write!(mix, "#!/bin/sh\ntouch \"$0.ran\"\nexit #{status}\n")
      File.chmod!(mix, 0o755)
      assert tick(root, check) == {:started, tip}
      idle!(root, mix <> ".ran")
      assert MainStatic.judged(root) == nil
    end

    File.write!(mix, "#!/bin/sh\necho credo is red\nexit 1\n")
    assert tick(root, check) == {:started, tip}
    assert %{status: "red"} = settled(root, tip)
  end

  # The tick returns within a bound whatever the check does.
  defp tick(root, check) do
    task = Task.async(fn -> MainStatic.tick(root, "main", check) end)

    case Task.yield(task, 5_000) do
      {:ok, result} -> result
      nil -> flunk("the tick waited on the static check")
    end
  end

  defp settled(root, tip, tries \\ 100) do
    case MainStatic.judged(root) do
      %{sha: ^tip} = judged ->
        judged

      _ when tries > 0 ->
        Process.sleep(50)
        settled(root, tip, tries - 1)

      other ->
        flunk("no verdict on #{tip}: #{inspect(other)}")
    end
  end

  # The check wrote `ran` and let the root go.
  defp idle!(root, ran, tries \\ 200) do
    held? = Lagrange.Loop.Warm.held?(Path.join(root, ".git/lagrange/main-static.lock"))

    cond do
      File.exists?(ran) and not held? -> File.rm!(ran)
      tries > 0 -> Process.sleep(50) && idle!(root, ran, tries - 1)
      true -> flunk("the check never let #{root} go")
    end
  end

  defp git!(dir, args) do
    {out, 0} = System.cmd("git", args, cd: dir, stderr_to_stdout: true)
    String.trim(out)
  end
end
