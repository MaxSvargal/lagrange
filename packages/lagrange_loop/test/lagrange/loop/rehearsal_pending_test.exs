# protects: `rehearse --stale` selects what the product's configured rehearsal_pending function returns for the checkout, a change with no record included, and only the stale records when none is configured
defmodule Lagrange.Loop.RehearsalPendingTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  alias Lagrange.Loop.Rehearsal

  defmodule Selector do
    @moduledoc false
    def names(root), do: ["old", "none", "old", Path.basename(root)]
  end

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

  @tag scenario: "coding-loop/FR-389/S1"
  test "a configured selector names the set, missing records included, sorted once",
       %{tmp_dir: dir} do
    root = checkout!(dir)
    assert Rehearsal.pending(root, {Selector, :names}) == ~w(checkout none old)
  end

  @tag scenario: "coding-loop/FR-351/S1"
  test "with no selector the stale records alone are selected", %{tmp_dir: dir} do
    root = checkout!(dir)
    assert Rehearsal.pending(root, nil) == ["old"]
    assert Rehearsal.pending(root, nil) == Rehearsal.stale(root)
  end

  test "a selector that names no function says so", %{tmp_dir: dir} do
    root = checkout!(dir)

    error =
      assert_raise ArgumentError, fn -> Rehearsal.pending(root, {Selector, :missing}) end

    assert error.message =~ "rehearsal_pending"
  end
end
