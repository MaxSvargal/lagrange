# protects: `rehearse --stale` selects the open changes whose record names another lib tree, and no change without a record
defmodule Lagrange.Loop.RehearsalPendingTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  alias Lagrange.Loop.Rehearsal

  defp write!(root, rel, body) do
    path = Path.join(root, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp git!(root, args) do
    {out, 0} = System.cmd("git", args, cd: root, stderr_to_stdout: true)
    out
  end

  # A checkout whose lib tree differs from the one `old` records, and `none`,
  # which holds no record.
  defp checkout!(dir) do
    root = Path.join(dir, "checkout")
    write!(root, "packages/lagrange_loop/lib/a.ex", "defmodule A, do: nil\n")
    write!(root, "openspec/changes/old/rehearsal.txt", "tree: old\noutcome: converged\n")
    write!(root, "openspec/changes/none/tasks.md", "- [ ] 1.1 Do\n")
    git!(root, ["init", "-q", "-b", "main"])
    git!(root, ["add", "-A"])
    git!(root, ["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-q", "-m", "base"])
    root
  end

  @tag scenario: "coding-loop/FR-351/S1"
  @tag subject: "coding-loop/FR-351/S1/the-selection"
  test "the stale records alone are selected", %{tmp_dir: dir} do
    root = checkout!(dir)
    assert Rehearsal.stale(root) == ["old"]
  end
end
