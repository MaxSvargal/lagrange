# protects: coding-loop/FR-510 gc frees a loop none of whose runs is parked, whatever its outcome, and keeps an unlanded branch head under refs/loop-attic before the branch goes
defmodule Lagrange.Loop.GcFinishedLoopTest do
  use Lagrange.Loop.Case, async: true

  import ExUnit.CaptureIO

  alias Lagrange.Loop.Store.{Loop, TaskRun}

  # A loop of change `c` that ended `waiting`, its worktree clean, its branch
  # holding `commits` commits the base lacks, and one task run in `state`.
  defp waiting_loop!(root, dir, state, commits) do
    loop =
      Ash.create!(
        Loop,
        %{repo_root: root, changes: ["c"], base: "main", kind: "code", owner: System.pid()},
        action: :start
      )

    branch = "loop/c/#{String.slice(loop.id, 0, 8)}"
    wt = Path.join(dir, "wt-c")
    git!(root, ["worktree", "add", "-q", "-b", branch, wt, "main"])

    for i <- Enum.to_list(1..commits//1) do
      write!(wt, "lib/c#{i}.ex", "c#{i}")
      git!(wt, ["add", "-A"])
      git!(wt, ["commit", "-q", "-m", "c: task 1.#{i}"])
    end

    loop = Ash.update!(loop, %{worktree: wt}, action: :place)

    run =
      Ash.create!(
        TaskRun,
        %{loop_id: loop.id, repo_root: root, change: "c", task: "1.1", branch: branch},
        action: :start
      )

    case state do
      :converged -> Ash.update!(run, %{}, action: :converge)
      :waiting -> Ash.update!(run, %{ask: "which key?", ref: "refs/loop/x/1.1"}, action: :park)
    end

    Ash.update!(loop, %{outcome: :waiting}, action: :finish)
    %{wt: wt, branch: branch, head: git!(wt, ["rev-parse", "HEAD"])}
  end

  defp gc(root),
    do: capture_io(fn -> Mix.Tasks.Lagrange.Loop.command(["gc"], root: root) end)

  defp branch?(root, b), do: git!(root, ["branch", "--list", b]) != ""

  @tag scenario: "coding-loop/FR-510/S1"
  test "a waiting loop whose runs all converged loses its worktree and branch", %{dir: dir} do
    root = repo!(dir, %{})
    l = waiting_loop!(root, dir, :converged, 0)

    out = gc(root)

    refute File.dir?(l.wt)
    refute branch?(root, l.branch)
    refute out =~ "parked:"
    assert out =~ "removed branch #{l.branch}"
  end

  @tag scenario: "coding-loop/FR-510/S2"
  test "an unlanded branch head is kept in the attic before the branch goes", %{dir: dir} do
    root = repo!(dir, %{})
    l = waiting_loop!(root, dir, :converged, 3)

    out = gc(root)

    refute branch?(root, l.branch)
    assert git!(root, ["rev-parse", "refs/loop-attic/" <> l.branch]) == l.head
    assert out =~ "kept refs/loop-attic/#{l.branch}: branch #{l.branch} holds 3 commits"
  end

  @tag scenario: "coding-loop/FR-510/S4"
  test "a branch that grew after an earlier copy keeps both heads and goes", %{dir: dir} do
    root = repo!(dir, %{})
    l = waiting_loop!(root, dir, :converged, 3)
    attic = "refs/loop-attic/" <> l.branch
    older = git!(root, ["rev-parse", l.head <> "~1"])
    git!(root, ["update-ref", attic, older])

    out = gc(root)

    second = attic <> "-" <> String.slice(l.head, 0, 8)
    refute branch?(root, l.branch)
    assert git!(root, ["rev-parse", attic]) == older
    assert git!(root, ["rev-parse", second]) == l.head
    assert out =~ "kept #{second}: branch #{l.branch} holds 3 commits"
    refute out =~ "could not remove"
  end

  @tag scenario: "coding-loop/FR-510/S3"
  test "a waiting loop with a waiting run keeps its worktree and branch", %{dir: dir} do
    root = repo!(dir, %{})
    l = waiting_loop!(root, dir, :waiting, 1)

    out = gc(root)

    assert File.dir?(l.wt)
    assert branch?(root, l.branch)
    assert out =~ "parked:"
    refute out =~ "loop-attic"
  end
end
