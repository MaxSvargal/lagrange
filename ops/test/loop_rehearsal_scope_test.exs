defmodule Ops.LoopRehearsalScopeTest do
  @moduledoc "The rehearsal step judges the commit's own changes at precommit and every open change at prepush (`coding-loop/FR-246`)."
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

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

  defp args_of(gate) do
    gate |> Ops.Gates.list() |> Enum.find(&(&1.name == "loop.rehearsal")) |> Map.fetch!(:args)
  end

  # protects: the step alone judges what it judges inside prepush
  @tag scenario: "coding-loop/FR-360/S1"
  test "the step run alone with the prepush arguments refuses the same changes",
       %{tmp_dir: dir} do
    lane!(dir)

    assert args_of(:prepush) == ["--scope", "all"]
    assert args_of(:precommit) == []

    assert {:error, text} = Ops.LoopRehearsal.step(dir, args_of(:prepush))
    for name <- ~w(c x y), do: assert(text =~ "rehearse #{name}")
  end

  # protects: the environment never switches a step's scope
  @tag scenario: "coding-loop/FR-360/S2"
  test "LAGRANGE_PREPUSH=1 does not switch the scope", %{tmp_dir: dir} do
    lane!(dir)

    script = """
    {:error, text} = Ops.LoopRehearsal.step(#{inspect(dir)}, [])
    IO.puts(inspect(String.split(text, "\\n")))
    {:error, _} = Ops.LoopRehearsal.step(#{inspect(dir)}, ["--scope", "bogus"])
    """

    paths = Enum.flat_map(:code.get_path(), &["-pa", to_string(&1)])

    {out, 0} =
      System.cmd("elixir", paths ++ ["-e", script],
        cd: dir,
        env: [{"LAGRANGE_PREPUSH", "1"}],
        stderr_to_stdout: true
      )

    assert out =~ "rehearse c"
    refute out =~ "rehearse x"
    refute out =~ "rehearse y"
  end

  # protects: the step reports how many changes it judged and in what scope
  test "a pass reports the scope and the count, 0 with the reason", %{tmp_dir: dir} do
    git!(dir, ["init", "-q", "-b", "main"])
    put!(dir, "README.md", "x\n")
    commit!(dir, "base")
    git!(dir, ["checkout", "-q", "-b", "work"])
    put!(dir, "README.md", "y\n")

    assert {:ok, %{scope: :all, judged: 0, unit: "changes", note: note}} =
             Ops.LoopRehearsal.step(dir, ["--scope", "all"])

    assert note =~ "no loop accounting file"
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

  # A branch that changes the runner, rehearses its open change `x` on this
  # tree and deletes change `gone`, whose name its trailers and paths still
  # carry.
  defp deleted!(dir, archived) do
    git!(dir, ["init", "-q", "-b", "main"])
    put!(dir, @runner, "defmodule Runner, do: nil\n")
    put!(dir, "openspec/changes/x/tasks.md", "- [ ] 1.1 Do\n")
    put!(dir, "openspec/changes/gone/tasks.md", "- [ ] 1.1 Do\n")
    commit!(dir, "base")
    git!(dir, ["checkout", "-q", "-b", "work"])
    File.rm_rf!(Path.join(dir, "openspec/changes/gone"))
    if archived, do: stale(dir, "archive/2026-11-01-gone")
    commit!(dir, "gone 1.1: drop\n\nChange: gone\nTask: 1.1")
    put!(dir, @runner, "defmodule Runner, do: :changed\n")
    tree = Ops.LoopRehearsal.tree(dir)
    put!(dir, "openspec/changes/x/rehearsal.txt", "cli: 1\nmodel: m\ntree: #{tree}\n")
    commit!(dir, "x 1.1: do\n\nChange: x\nTask: 1.1")
    dir
  end

  @tag scenario: "coding-loop/FR-246/S6"
  test "prepush skips a change the diff deleted with no archived copy, as pending/1 does",
       %{tmp_dir: dir} do
    deleted!(dir, false)

    assert Ops.LoopRehearsal.pending(dir, base: "main") == []
    assert Ops.LoopRehearsal.run(dir, base: "main", scope: :all) == :ok
  end

  @tag scenario: "coding-loop/FR-246/S4"
  test "prepush still judges a deleted change whose archived copy is stale", %{tmp_dir: dir} do
    deleted!(dir, true)
    assert Ops.LoopRehearsal.run(dir, base: "main", scope: :all) == :ok

    git!(dir, ["rm", "-q", "openspec/changes/x/rehearsal.txt"])

    git!(dir, ["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-q", "-m", "drop x record"])

    assert {:error, text} = Ops.LoopRehearsal.run(dir, base: "main", scope: :all)
    assert text =~ "rehearse gone"
  end

  # protects: a draft change is never rehearsed for its directory alone, an approved one still is, and a Change: trailer names a draft anyway
  @tag scenario: "coding-loop/FR-246/S8"
  test "a draft change is skipped, an approved change is still required", %{tmp_dir: dir} do
    git!(dir, ["init", "-q", "-b", "main"])
    put!(dir, @runner, "defmodule Runner, do: nil\n")
    commit!(dir, "base")
    git!(dir, ["checkout", "-q", "-b", "work"])
    put!(dir, @runner, "defmodule Runner, do: :changed\n")

    for {name, status} <- [{"d", "draft"}, {"a", "approved"}] do
      put!(
        dir,
        "openspec/changes/#{name}/.openspec.yaml",
        "schema: lagrange\nstatus: #{status}\n"
      )

      put!(dir, "openspec/changes/#{name}/tasks.md", "- [ ] 1.1 Do\n")
    end

    commit!(dir, "runner and two changes")

    assert {:error, text} = Ops.LoopRehearsal.run(dir, base: "main", scope: :all)
    assert text =~ "rehearse a"
    refute text =~ "rehearse d"
    assert Ops.LoopRehearsal.pending(dir, base: "main") == ["a"]

    put!(dir, "openspec/changes/d/tasks.md", "- [ ] 1.1 Do it\n")
    commit!(dir, "name the draft\n\nChange: d")

    assert {:error, named} = Ops.LoopRehearsal.run(dir, base: "main", scope: :all)
    assert named =~ "rehearse d"
    assert Enum.sort(Ops.LoopRehearsal.pending(dir, base: "main")) == ["a", "d"]
  end
end
