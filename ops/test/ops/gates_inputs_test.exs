defmodule Ops.GatesInputsTest do
  @moduledoc "gates/FR-031: the eight whole-tree steps of the Lagrange gate key on their own inputs."
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @eight ~w(boundary.packages sobelow gate_answers quarantine task_ledger prompt_names dead_paths text)

  @files %{
    ".gitignore" => "/_build/\n",
    "mix.exs" => "# root\n",
    "docs/a.md" => "a\n",
    "openspec/changes/a/tasks.md" => "- [ ] 1.1 one\n",
    "packages/p/mix.exs" => "# p\n",
    "packages/p/lib/p/a.ex" => "defmodule P.A do\nend\n",
    "packages/p/test/p/a_test.exs" => "defmodule P.ATest do\nend\n"
  }

  defp git!(dir, args) do
    {out, 0} =
      System.cmd("git", ["-c", "user.name=t", "-c", "user.email=t@t" | args],
        cd: dir,
        stderr_to_stdout: true
      )

    out
  end

  # The tree of a repository holding `@files`, then of one holding them after `change`.
  defp trees(dir, change) do
    git!(dir, ["init", "-q", "-b", "main"])
    write(dir, @files)
    first = commit(dir)
    write(dir, change)
    {first, commit(dir)}
  end

  defp write(dir, files) do
    for {rel, body} <- files do
      File.mkdir_p!(Path.dirname(Path.join(dir, rel)))
      File.write!(Path.join(dir, rel), body)
    end
  end

  defp commit(dir) do
    git!(dir, ["add", "-A"])
    git!(dir, ["commit", "-q", "--allow-empty", "-m", "c"])
    String.trim(git!(dir, ["rev-parse", "HEAD^{tree}"]))
  end

  defp keys(dir, tree) do
    steps = Enum.filter(Gatehouse.Gates.steps(:precommit), &(&1.name in @eight))
    assert Enum.sort(Enum.map(steps, & &1.name)) == Enum.sort(@eight)
    Gatehouse.StepKey.keys(steps, Map.new(@eight, &{&1, ""}), dir, tree: tree)
  end

  defp differing(dir, change) do
    {first, second} = trees(dir, change)
    {a, b} = {keys(dir, first), keys(dir, second)}
    assert map_size(a) == length(@eight)
    @eight |> Enum.reject(&(a[&1] == b[&1])) |> Enum.sort()
  end

  @tag scenario: "gates/FR-031/S1"
  test "a tick reaches two of the eight", %{tmp_dir: tmp} do
    changed = differing(tmp, %{"openspec/changes/a/tasks.md" => "- [x] 1.1 one\n"})
    assert changed == Enum.sort(~w(task_ledger text))
  end

  @tag scenario: "gates/FR-031/S2"
  test "a code edit reaches the code readers", %{tmp_dir: tmp} do
    changed = differing(tmp, %{"packages/p/lib/p/a.ex" => "defmodule P.A do\n  @x 1\nend\n"})
    assert changed == Enum.sort(~w(boundary.packages sobelow gate_answers text))
  end

  @tag scenario: "gates/FR-031/S3"
  test "a test edit leaves sobelow alone", %{tmp_dir: tmp} do
    changed =
      differing(tmp, %{"packages/p/test/p/a_test.exs" => "defmodule P.ATest do\n  @x 1\nend\n"})

    assert changed == Enum.sort(~w(boundary.packages quarantine gate_answers text))
  end

  @tag scenario: "gates/FR-031/S4"
  test "a new file reaches the path readers", %{tmp_dir: tmp} do
    changed = differing(tmp, %{"packages/p/lib/p/b.ex" => "defmodule P.B do\nend\n"})
    assert "dead_paths" in changed and "prompt_names" in changed
  end
end
