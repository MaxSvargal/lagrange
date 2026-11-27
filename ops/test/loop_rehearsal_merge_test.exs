defmodule Ops.LoopRehearsalMergeTest do
  @moduledoc "During a merge, the rehearsal step at precommit names the lane's own changes, not the merged side's (`coding-loop/FR-669`)."
  use ExUnit.Case, async: true

  # protects: a lane's merge commit of main is judged by the lane's changes, not every change main touched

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

  # A lane `work` that changes the runner under `Change: c`, a main that
  # changed change `m` since the fork, both records stale, and main merged
  # into the lane with `--no-commit`.
  defp merging!(dir) do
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
    merging!(dir)

    assert {:error, text} = Ops.LoopRehearsal.run(dir, base: "main", scope: :touched)
    assert text =~ "rehearse c"
    refute text =~ "rehearse m"
  end

  @tag scenario: "coding-loop/FR-669/S2"
  test "a path the merge changed by hand names its change", %{tmp_dir: dir} do
    merging!(dir)
    put!(dir, "openspec/changes/m/tasks.md", "- [x] 1.1 Do it\n")

    assert {:error, text} = Ops.LoopRehearsal.run(dir, base: "main", scope: :touched)
    assert text =~ "rehearse m"
  end
end
