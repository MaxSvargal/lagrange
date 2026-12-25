defmodule Lagrange.Loop.WorktreeTest do
  # protects: a change runs in its own worktree and branch, cut from the
  # configured base or a run's branch, one runner commit per passing task.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Worktree

  @two %{"c" => %{tasks: tasks(["1.1 First", "1.2 Second"])}}

  @tag scenario: "coding-loop/FR-001/S1"
  test "a fresh run commits one task per commit and leaves the checkout alone", %{dir: dir} do
    root = repo!(dir, @two)
    head = git!(root, ["rev-parse", "HEAD"])

    {{:ok, :converged, loop}, _} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}, %{write: %{"lib/b.ex" => "b"}}])

    branch = Worktree.branch("c", String.slice(loop.id, 0, 8))
    assert subjects(root, branch) == ["C 1.1", "C 1.2"]
    assert git!(root, ["rev-parse", "HEAD"]) == head
    assert git!(root, ["status", "--porcelain"]) == ""
    assert git!(root, ["branch", "--show-current"]) == "main"
  end

  @tag scenario: "coding-loop/FR-001/S2"
  test "--from continues on that run's branch tip", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 First"])}})
    {{:ok, :converged, first}, _} = run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}])
    old = Worktree.branch("c", String.slice(first.id, 0, 8))
    wt = worktree(first)
    write!(wt, "openspec/changes/c/contract.yaml", "scenarios: []\n")

    File.write!(
      Path.join(wt, "openspec/changes/c/tasks.md"),
      tasks(["1.1 First", "1.2 Second"]) |> String.replace("- [ ] 1.1", "- [x] 1.1")
    )

    git!(wt, ["add", "-A"])
    git!(wt, ["commit", "-q", "-m", "fix the contract"])
    tip = git!(root, ["rev-parse", old])

    {{:ok, :converged, second}, _} =
      run_loop(root, ["c"], [%{write: %{"lib/b.ex" => "b"}}], from: String.slice(first.id, 0, 6))

    branch = Worktree.branch("c", String.slice(second.id, 0, 8))
    assert git!(root, ["merge-base", "--is-ancestor", tip, branch]) == ""
    assert subjects(root, branch, tip) == ["C 1.2"]
  end

  @tag scenario: "coding-loop/FR-001/S3"
  test "with no --base the branch is cut from and graded against the configured base", %{dir: dir} do
    root = repo!(dir, @two, base: "develop")
    git!(root, ["branch", "develop"])
    git!(root, ["switch", "-q", "-c", "feature"])
    write!(root, "lib/feature.ex", "feature")
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "feature work"])
    develop = git!(root, ["rev-parse", "develop"])

    {{:ok, :converged, loop}, _} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}, %{write: %{"lib/b.ex" => "b"}}])

    branch = Worktree.branch("c", String.slice(loop.id, 0, 8))
    assert git!(root, ["rev-parse", "#{branch}~2"]) == develop
    assert loop.base == "develop"
    assert_received {:check, "precommit", "develop", _}
    refute_received {:check, _, "main", _}
  end

  @tag scenario: "testing/FR-1184/S4"
  test "a change's worktree holds a clone of the loop checkout's assets/node_modules", %{dir: dir} do
    root = repo!(dir, @two)
    write!(root, "assets/package.json", "{}\n")
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "assets"])
    write!(root, "assets/node_modules/pkg/marker", "installed")
    path = Path.join(dir, "wt")

    assert :ok = Worktree.create(root, path, "loop/x/1", "main", prepare: false)

    assert {:ok, %File.Stat{type: :directory}} =
             File.lstat(Path.join(path, "assets/node_modules"))

    assert File.read!(Path.join(path, "assets/node_modules/pkg/marker")) == "installed"
  end

  @tag scenario: "coding-loop/FR-2692/S1"
  test "a fresh run worktree merges with the drivers mix setup registers", %{dir: dir} do
    root = repo!(dir, @two)
    path = Path.join(dir, "wt")

    assert :ok = Worktree.create(root, path, "loop/x/1", "main", prepare: false)

    assert git!(path, ["config", "--get", "merge.tasks.driver"]) =~
             ~r{gatehouse/priv/tasks_merge\.exs %O %A %B %P %L$}

    assert git!(path, ["config", "--get", "merge.po.driver"]) =~ "gatehouse/priv/po_merge.exs"

    assert git!(path, ["config", "--get", "merge.bookkeeping.driver"]) =~
             "gatehouse/priv/bookkeeping_merge.exs"
  end
end
