# protects: coding-loop/FR-261 a loop reads its dependencies on main, whatever origin/green names
defmodule Lagrange.Loop.GreenStartDependencyTest do
  use ExUnit.Case, async: true

  import Lagrange.Loop.Case, only: [repo!: 2, git!: 2, archive!: 2, planned: 2, tasks: 1]

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  alias Lagrange.Loop.{Git, Tasks}

  @held "held by its dependency 12-ledger, which has not landed"

  defp ledger,
    do: planned("status: approved\n", %{tasks: tasks(["1.1 Ledger in `lib/b/ledger.ex`"])})

  defp form(dep),
    do:
      planned("status: approved\ndepends_on: [#{dep}]\n", %{
        tasks: tasks(["1.1 Post through `lib/b/ledger.ex`"])
      })

  defp root(dir, dep, archive?) do
    root = repo!(dir, %{"12-ledger" => ledger(), "c" => form(dep)})
    git!(root, ["update-ref", "refs/remotes/origin/green", "main"])

    if archive? do
      git!(root, ["rm", "-r", "-q", "openspec/changes/12-ledger"])
      archive!(root, "12-ledger")
    end

    root
  end

  defp held(root, start) do
    tree = Path.join(Path.dirname(root), "at-start")
    git!(root, ["worktree", "add", "-q", "--detach", tree, start])
    {_picked, skipped} = Tasks.pick(tree, "c")
    for {%{id: "1.1"}, reason} <- skipped, do: reason
  end

  for {name, dep, archive?, held} <- [
        {"open", "12-ledger", false, [@held]},
        {"archived by its full name", "12-ledger", true, []},
        {"archived by number", "12", true, []},
        {"dangling", "99-gone", false, []}
      ] do
    @tag scenario: "coding-loop/FR-261/S3"
    test "a dependency #{name}: starts from main, holds #{inspect(held)}", %{tmp_dir: dir} do
      root = root(dir, unquote(dep), unquote(archive?))
      start = Git.start_point(root, "main")

      assert start == "main"
      assert held(root, start) == unquote(held)
    end
  end
end
