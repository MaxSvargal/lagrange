# protects: coding-loop/FR-511 gc keeps a branch checked out in a worktree it keeps, prints removed only for what is gone, names each refused removal with git's reason and exits non-zero
defmodule Lagrange.Loop.GcReportTest do
  use Lagrange.Loop.Case, async: true

  import ExUnit.CaptureIO

  alias Lagrange.Loop.Store.{Loop, TaskRun}

  defp loop!(root, change, outcome) do
    loop =
      Ash.create!(
        Loop,
        %{repo_root: root, changes: [change], base: "main", kind: "code", owner: System.pid()},
        action: :start
      )

    branch = "loop/#{change}/#{String.slice(loop.id, 0, 8)}"
    git!(root, ["branch", branch, "main"])
    %{loop: Ash.update!(loop, %{outcome: outcome}, action: :finish), branch: branch}
  end

  defp gc(root, args \\ []),
    do: capture_io(fn -> Mix.Tasks.Lagrange.Loop.command(["gc" | args], root: root) end)

  defp branch?(root, b), do: git!(root, ["branch", "--list", b]) != ""

  @tag scenario: "coding-loop/FR-511/S1"
  test "a branch checked out in a kept worktree is listed as kept", %{dir: dir} do
    root = repo!(dir, %{})
    held = "loop/other/0123abcd"
    git!(root, ["branch", held, "main"])
    %{loop: loop} = loop!(root, "c", :waiting)
    wt = Path.join(dir, "wt-parked")
    git!(root, ["worktree", "add", "-q", wt, held])
    Ash.update!(loop, %{worktree: wt}, action: :place)

    TaskRun
    |> Ash.create!(
      %{loop_id: loop.id, repo_root: root, change: "c", task: "1.1", branch: held},
      action: :start
    )
    |> Ash.update!(%{ask: "which key?", ref: "refs/loop/c/1.1"}, action: :park)

    dry = gc(root, ["--dry-run"])
    out = gc(root)

    for o <- [dry, out] do
      assert o =~ "kept branch #{held}: checked out at ", o
      assert o =~ Path.basename(wt)
      refute o =~ "remove branch #{held}"
      refute o =~ "removed branch #{held}"
    end

    assert branch?(root, held)
    assert File.dir?(wt)
  end

  @tag scenario: "coding-loop/FR-511/S2"
  test "a refused removal is named with git's reason and the rest still goes", %{dir: dir} do
    root = repo!(dir, %{})
    gone = loop!(root, "a", :converged)
    refused = loop!(root, "b", :converged)
    write!(root, ".git/refs/heads/#{refused.branch}.lock", "")

    out =
      capture_io(fn ->
        assert_raise Mix.Error, fn ->
          Mix.Tasks.Lagrange.Loop.command(["gc"], root: root)
        end
      end)

    refute branch?(root, gone.branch)
    assert out =~ "removed branch #{gone.branch}"
    assert branch?(root, refused.branch)
    refute out =~ "removed branch #{refused.branch}"
    assert out =~ ~r/could not remove #{Regex.escape(refused.branch)}: .*lock/
  end
end
