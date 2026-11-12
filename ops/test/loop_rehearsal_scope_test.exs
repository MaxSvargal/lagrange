defmodule Ops.LoopRehearsalScopeTest do
  @moduledoc "The rehearsal step judges the commit's own changes at precommit and every open change at prepush (`coding-loop/FR-246`)."
  use ExUnit.Case, async: true

  @moduletag :tmp_dir

  @lib "packages/lagrange_loop/lib"
  @runner @lib <> "/lagrange/loop/runner.ex"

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

  defp stale(dir, name),
    do: put!(dir, "openspec/changes/#{name}/rehearsal.txt", "cli: 1\nmodel: m\ntree: old\n")

  defp lane!(dir) do
    git!(dir, ["init", "-q", "-b", "main"])
    put!(dir, @runner, "defmodule Runner, do: nil\n")

    for name <- ~w(c x y) do
      put!(dir, "openspec/changes/#{name}/tasks.md", "- [ ] 1.1 Do\n")
      stale(dir, name)
    end

    commit!(dir, "base")
    git!(dir, ["checkout", "-q", "-b", "work"])

    for name <- ~w(x y) do
      put!(dir, "openspec/changes/#{name}/tasks.md", "- [x] 1.1 Do\n")
      commit!(dir, "#{name} 1.1: do\n\nChange: #{name}\nTask: 1.1")
    end

    put!(dir, "openspec/changes/c/tasks.md", "- [x] 1.1 Do\n")
    put!(dir, @runner, "defmodule Runner, do: :changed\n")
    dir
  end

  @tag scenario: "coding-loop/FR-246/S5"
  test "precommit judges the change the commit touches and leaves the others alone",
       %{tmp_dir: dir} do
    lane!(dir)

    assert {:error, text} = Ops.LoopRehearsal.run(dir, base: "main", scope: :touched)
    assert text =~ "rehearse c"
    refute text =~ "rehearse x"
    refute text =~ "rehearse y"
  end

  @tag scenario: "coding-loop/FR-246/S6"
  test "prepush judges every open change with a rehearsal", %{tmp_dir: dir} do
    lane!(dir)

    assert {:error, text} = Ops.LoopRehearsal.run(dir, base: "main", scope: :all)
    assert text =~ "rehearse c"
    assert text =~ "rehearse x"
    assert text =~ "rehearse y"
  end

  defp land!(dir, trailer) do
    git!(dir, ["init", "-q", "-b", "main"])
    put!(dir, @runner, "defmodule Runner, do: nil\n")
    put!(dir, "openspec/changes/x/tasks.md", "- [ ] 1.1 Do\n")
    commit!(dir, "base")
    git!(dir, ["checkout", "-q", "-b", "lane/x"])
    put!(dir, @runner, "defmodule Runner, do: :changed\n")
    tree = Ops.LoopRehearsal.tree(dir)
    put!(dir, "openspec/changes/x/rehearsal.txt", "cli: 1\nmodel: m\ntree: #{tree}\n")
    commit!(dir, "Change the runner" <> trailer)
    git!(dir, ["checkout", "-q", "-b", "land/batch", "main"])
    git!(dir, ~w(-c user.name=t -c user.email=t@t merge -q --no-ff lane/x -m Merge))
    dir
  end

  test "precommit on a land branch reads the trailers of the lane commits it merges",
       %{tmp_dir: dir} do
    land!(dir, "\n\nChange: x\nTask: 1.1")

    assert Ops.LoopRehearsal.run(dir, base: "main", scope: :touched) == :ok
  end

  test "a merged accounting change with no trailer anywhere still names no change",
       %{tmp_dir: dir} do
    land!(dir, "")

    assert {:error, text} = Ops.LoopRehearsal.run(dir, base: "main", scope: :touched)
    assert text =~ "names no change"
  end
end
