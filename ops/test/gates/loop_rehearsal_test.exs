defmodule Ops.Gates.LoopRehearsalTest do
  @moduledoc "A diff to the loop's accounting lands after a rehearsal of its tree (`coding-loop/FR-246`)."
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @lib "packages/lagrange_loop/lib"
  @runner @lib <> "/lagrange/loop/runner.ex"
  @rehearsal "openspec/changes/c/rehearsal.txt"

  defp git!(dir, args) do
    {out, 0} = System.cmd("git", args, cd: dir, stderr_to_stdout: true)
    String.trim(out)
  end

  defp put!(dir, rel, body) do
    path = Path.join(dir, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp commit!(dir, message) do
    git!(dir, ["add", "-A"])
    git!(dir, ["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-q", "-m", message])
  end

  defp lane!(dir) do
    git!(dir, ["init", "-q", "-b", "main"])
    put!(dir, @runner, "defmodule Runner, do: nil\n")
    put!(dir, @lib <> "/lagrange/loop/agent/cli.ex", "defmodule Cli, do: nil\n")
    put!(dir, "packages/lagrange_loop/test/a_test.exs", "# a\n")
    put!(dir, "openspec/changes/c/tasks.md", "- [ ] 1.1 Do\n")
    commit!(dir, "base")
    git!(dir, ["checkout", "-q", "-b", "work"])
    put!(dir, "openspec/changes/c/tasks.md", "- [x] 1.1 Do\n")
    commit!(dir, "c 1.1: do\n\nChange: c\nTask: 1.1")
    dir
  end

  defp rehearsal!(dir, tree),
    do:
      put!(
        dir,
        @rehearsal,
        "cli: 1.0.0\nmodel: m\ntree: #{tree}\nstatus:\n  s: peak 1, budget 2\n"
      )

  defp run(dir), do: Ops.LoopRehearsal.run(dir, base: "main")

  @tag scenario: "coding-loop/FR-246/S1"
  test "an accounting diff without a rehearsal fails the step", %{tmp_dir: dir} do
    lane!(dir)
    put!(dir, @runner, "defmodule Runner, do: :changed\n")

    assert {:error, text} = run(dir)
    assert text =~ "mix lagrange.loop rehearse c"
  end

  @tag scenario: "coding-loop/FR-246/S1"
  test "a diff under agent/ needs a rehearsal too", %{tmp_dir: dir} do
    lane!(dir)
    put!(dir, @lib <> "/lagrange/loop/agent/cli.ex", "defmodule Cli, do: :changed\n")

    assert {:error, text} = run(dir)
    assert text =~ "mix lagrange.loop rehearse c"
  end

  @tag scenario: "coding-loop/FR-246/S2"
  test "a rehearsal of another tree fails, one of this tree passes, other diffs need none",
       %{tmp_dir: dir} do
    lane!(dir)
    base = git!(dir, ["rev-parse", "main:" <> @lib])
    put!(dir, @runner, "defmodule Runner, do: :changed\n")

    rehearsal!(dir, base)
    assert {:error, text} = run(dir)
    assert text =~ "mix lagrange.loop rehearse c"

    rehearsal!(dir, Ops.LoopRehearsal.tree(dir))
    assert run(dir) == :ok

    commit!(dir, "c 1.2: runner\n\nChange: c\nTask: 1.2")
    assert run(dir) == :ok

    git!(dir, ["checkout", "-q", "-b", "tests-only", "main"])
    put!(dir, "packages/lagrange_loop/test/a_test.exs", "# b\n")
    commit!(dir, "c 1.3: test\n\nChange: c\nTask: 1.3")
    refute File.exists?(Path.join(dir, @rehearsal))
    assert run(dir) == :ok
  end

  @tag scenario: "coding-loop/FR-246/S4"
  test "the rehearsal of an archived change counts, one of another tree fails", %{tmp_dir: dir} do
    lane!(dir)
    File.mkdir_p!(Path.join(dir, "openspec/changes/archive"))
    git!(dir, ["mv", "openspec/changes/c", "openspec/changes/archive/2026-11-09-c"])
    put!(dir, @runner, "defmodule Runner, do: :changed\n")
    archived = "openspec/changes/archive/2026-11-09-c/rehearsal.txt"

    put!(dir, archived, "tree: #{git!(dir, ["rev-parse", "main:" <> @lib])}\n")
    assert {:error, text} = run(dir)
    assert text =~ "mix lagrange.loop rehearse c"

    put!(dir, archived, "tree: #{Ops.LoopRehearsal.tree(dir)}\n")
    assert run(dir) == :ok
  end

  defp record_on_main!(dir, tree) do
    git!(dir, ["checkout", "-q", "main"])
    put!(dir, "openspec/changes/d/rehearsal.txt", "tree: #{tree}\n")
    commit!(dir, "d record")
    git!(dir, ["checkout", "-q", "work"])
    git!(dir, ["-c", "user.name=t", "-c", "user.email=t@t", "merge", "-q", "main", "-m", "merge"])
  end

  @tag scenario: "coding-loop/FR-1497/S1"
  test "another change's rehearsal of the same tree passes and is named", %{tmp_dir: dir} do
    lane!(dir)
    put!(dir, @runner, "defmodule Runner, do: :changed\n")
    tree = Ops.LoopRehearsal.tree(dir)
    git!(dir, ["checkout", "-q", "--", @runner])
    record_on_main!(dir, tree)
    put!(dir, @runner, "defmodule Runner, do: :changed\n")

    assert {:ok, %{note: note}} = Ops.LoopRehearsal.judge(dir, base: "main")
    assert note =~ "d"
  end

  @tag scenario: "coding-loop/FR-1497/S2"
  test "no record of the tree still fails", %{tmp_dir: dir} do
    lane!(dir)
    record_on_main!(dir, git!(dir, ["rev-parse", "main:" <> @lib]))
    put!(dir, @runner, "defmodule Runner, do: :changed\n")

    assert {:error, text} = run(dir)
    assert text =~ "mix lagrange.loop rehearse c"
  end
end
