defmodule Ops.LoopRehearsalMergeTest do
  @moduledoc """
  At `precommit` a merge judges the work's own changes, not the ones the
  merge brings in (`coding-loop/FR-246`, `coding-loop/FR-390`,
  `coding-loop/FR-669`).
  """
  use ExUnit.Case, async: true

  # protects: a merge commit of main into a branch is judged by the branch's own changes, not by every change main brought in,
  # and a path the merge changed by hand names its change

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @lib "packages/lagrange_loop/lib"
  @runner @lib <> "/lagrange/loop/runner.ex"
  @prompt @lib <> "/lagrange/loop/prompt.ex"
  @brought ~w(m1 m2 m3)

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

  defp rehearsed!(dir, name),
    do:
      put!(
        dir,
        "openspec/changes/#{name}/rehearsal.txt",
        "cli: 1\nmodel: m\ntree: #{Ops.LoopRehearsal.tree(dir)}\n"
      )

  # Branch `work` changes the runner for change `own`, rehearsed on its tree;
  # main then changes the prompt and adds changes m1..m3, each rehearsed on
  # main's tree, the way 794 records reached a loop branch on dev1.
  defp diverged!(dir) do
    git!(dir, ["init", "-q", "-b", "main"])
    put!(dir, @runner, "defmodule Runner, do: nil\n")
    put!(dir, @prompt, "defmodule Prompt, do: nil\n")
    commit!(dir, "base")

    git!(dir, ["checkout", "-q", "-b", "work"])
    put!(dir, "openspec/changes/own/tasks.md", "- [x] 1.1 Do\n")
    put!(dir, @runner, "defmodule Runner, do: :changed\n")
    rehearsed!(dir, "own")
    commit!(dir, "own 1.1: do\n\nChange: own\nTask: 1.1")

    git!(dir, ["checkout", "-q", "main"])
    put!(dir, @prompt, "defmodule Prompt, do: :changed\n")

    for name <- @brought do
      put!(dir, "openspec/changes/#{name}/tasks.md", "- [x] 1.1 Do\n")
      rehearsed!(dir, name)
    end

    commit!(dir, "main moves\n\nChange: m1")
    dir
  end

  defp merging!(dir, into, from) do
    git!(dir, ["checkout", "-q", into])
    git!(dir, ~w(-c user.name=t -c user.email=t@t merge -q --no-commit --no-ff) ++ [from])
    dir
  end

  @tag scenario: "coding-loop/FR-246/S5"
  test "a merge of main into the branch judges the branch's change, not main's",
       %{tmp_dir: dir} do
    dir |> diverged!() |> merging!("work", "main")

    assert {:error, text} = Ops.LoopRehearsal.run(dir, base: "main", scope: :touched)
    assert text =~ "rehearse own"
    for name <- @brought, do: refute(text =~ "rehearse #{name}")

    rehearsed!(dir, "own")
    git!(dir, ["add", "-A"])

    assert {:ok, %{judged: 1, base_note: note}} =
             Ops.LoopRehearsal.judge(dir, base: "main", scope: :touched)

    for name <- @brought, do: assert(note =~ name)
  end

  @tag scenario: "coding-loop/FR-246/S5"
  test "a merge of the branch into main still judges the branch's change", %{tmp_dir: dir} do
    diverged!(dir)
    git!(dir, ["checkout", "-q", "-b", "land", "main"])
    merging!(dir, "land", "work")

    assert {:error, text} = Ops.LoopRehearsal.run(dir, base: "main", scope: :touched)
    assert text =~ "rehearse own"
    for name <- @brought, do: refute(text =~ "rehearse #{name}")
  end

  # A lane `work` that changes the runner under `Change: c`, a main that
  # changed change `m` since the fork, both records stale, and main merged
  # into the lane with `--no-commit`.
  defp lane_merging!(dir) do
    git!(dir, ["init", "-q", "-b", "main"])
    put!(dir, @runner, "defmodule Runner, do: nil\n")

    for name <- ~w(c m) do
      put!(dir, "openspec/changes/#{name}/tasks.md", "- [ ] 1.1 Do\n")
      put!(dir, "openspec/changes/#{name}/rehearsal.txt", "cli: 1\nmodel: m\ntree: old\n")
    end

    commit!(dir, "base")
    git!(dir, ["checkout", "-q", "-b", "work"])
    put!(dir, @runner, "defmodule Runner, do: :changed\n")
    commit!(dir, "c 1.1: change the runner\n\nChange: c\nTask: 1.1")

    git!(dir, ["checkout", "-q", "main"])
    put!(dir, "openspec/changes/m/tasks.md", "- [x] 1.1 Do\n")
    commit!(dir, "m 1.1: do\n\nChange: m\nTask: 1.1")

    git!(dir, ["checkout", "-q", "work"])
    git!(dir, ~w(-c user.name=t -c user.email=t@t merge -q --no-ff --no-commit main))
    dir
  end

  @tag scenario: "coding-loop/FR-669/S1"
  test "a clean merge of main names the lane's change, not main's", %{tmp_dir: dir} do
    lane_merging!(dir)

    assert {:error, text} = Ops.LoopRehearsal.run(dir, base: "main", scope: :touched)
    assert text =~ "rehearse c"
    refute text =~ "rehearse m"
  end

  @tag scenario: "coding-loop/FR-669/S2"
  test "a path the merge changed by hand names its change", %{tmp_dir: dir} do
    lane_merging!(dir)
    put!(dir, "openspec/changes/m/tasks.md", "- [x] 1.1 Do it\n")

    assert {:error, text} = Ops.LoopRehearsal.run(dir, base: "main", scope: :touched)
    assert text =~ "rehearse m"
  end
end
