defmodule Ops.LoopRehearsalOwnTreeTest do
  @moduledoc "At `--scope all` a change is judged by the tree it landed, not made stale by a later commit of another change (`coding-loop/FR-246`)."
  use ExUnit.Case, async: true

  @moduletag :tmp_dir

  @lib "packages/lagrange_loop/lib"
  @runner @lib <> "/lagrange/loop/runner.ex"
  @slot @lib <> "/lagrange/loop/slot.ex"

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

  defp record!(dir, name, tree),
    do:
      put!(
        dir,
        "openspec/changes/#{name}/rehearsal.txt",
        "cli: 1\nmodel: m\ntree: #{tree}\noutcome: converged\n"
      )

  # A range where change `y` lands a task with a record of the tree it ran
  # on, change `x` changes `runner.ex` with a record of the tree before or
  # after its commit, and a later commit with no trailer changes `later`.
  defp range!(dir, x_record, later) do
    git!(dir, ["init", "-q", "-b", "main"])
    put!(dir, @runner, "defmodule Runner, do: nil\n")
    put!(dir, @slot, "defmodule Slot, do: nil\n")

    for name <- ~w(x y), do: put!(dir, "openspec/changes/#{name}/tasks.md", "- [ ] 1.1 Do\n")

    commit!(dir, "base")
    git!(dir, ["checkout", "-q", "-b", "work"])
    before = Ops.LoopRehearsal.tree(dir)
    put!(dir, "openspec/changes/y/tasks.md", "- [x] 1.1 Do\n")
    record!(dir, "y", before)
    commit!(dir, "y 1.1: do\n\nChange: y\nTask: 1.1")

    put!(dir, @runner, "defmodule Runner, do: :changed\n")
    put!(dir, "openspec/changes/x/tasks.md", "- [x] 1.1 Do\n")
    record!(dir, "x", if(x_record == :after, do: Ops.LoopRehearsal.tree(dir), else: before))
    commit!(dir, "x 1.1: change the runner\n\nChange: x\nTask: 1.1")

    put!(dir, later, "defmodule Later, do: :fixed\n")
    commit!(dir, "Fix the loop")
    dir
  end

  # protects: a later lib commit leaves the records of x and y, each of its own commit's tree, current
  test "a later lib commit does not fail the changes that landed before it", %{tmp_dir: dir} do
    range!(dir, :after, @slot)

    assert {:ok, report} = Ops.LoopRehearsal.judge(dir, base: "main", scope: :all)
    assert report.judged == 2
    assert report.base_note =~ "x, y"
    assert Ops.LoopRehearsal.run(dir, base: "main", scope: :all) == :ok
  end

  # protects: a change whose commit changes runner.ex still fails with a record of the tree before it
  test "a change with a record of the tree before its accounting commit still fails",
       %{tmp_dir: dir} do
    range!(dir, :before, @slot)

    assert {:error, text} = Ops.LoopRehearsal.judge(dir, base: "main", scope: :all)
    assert text =~ "run mix lagrange.loop rehearse x"
    refute text =~ "rehearse y"
  end

  # protects: after an accounting commit that names no change every change needs a record of this tree
  test "an accounting commit that names no change fails every change until one records this tree",
       %{tmp_dir: dir} do
    range!(dir, :after, @runner)

    assert {:error, text} = Ops.LoopRehearsal.judge(dir, base: "main", scope: :all)
    assert text =~ "run mix lagrange.loop rehearse x"
    assert text =~ "run mix lagrange.loop rehearse y"

    record!(dir, "y", Ops.LoopRehearsal.tree(dir))
    commit!(dir, "y rehearsal\n\nChange: y")

    assert Ops.LoopRehearsal.run(dir, base: "main", scope: :all) == :ok
  end
end
