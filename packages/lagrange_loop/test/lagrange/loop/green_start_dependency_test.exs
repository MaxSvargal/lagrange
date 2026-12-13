# protects: coding-loop/FR-261 a loop starts from green only while its dependencies are as on main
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

  for {name, dep, archive?, start, held} <- [
        {"open", "12-ledger", false, "origin/green", [@held]},
        {"archived by its full name", "12-ledger", true, "main", []},
        {"archived by number", "12", true, "main", []},
        {"dangling", "99-gone", false, "origin/green", []}
      ] do
    @tag scenario: "coding-loop/FR-261/S3"
    test "a dependency #{name}: starts from #{start}, holds #{inspect(held)}", %{tmp_dir: dir} do
      root = root(dir, unquote(dep), unquote(archive?))
      start = Git.start_point(root, "main", ["c"])

      assert start == unquote(start)
      assert held(root, start) == unquote(held)
    end
  end
end
