# protects: coding-loop/FR-353 gc counts a run live from its systemd unit, ages out the worktree of no live run after worktree_ttl_days with its uncommitted files saved on refs/loop-attic and its branch kept, and never ages a worktree a waiting or stalled run uses
defmodule Lagrange.Loop.GcTtlTest do
  use Lagrange.Loop.Case, async: false

  import ExUnit.CaptureIO

  alias Lagrange.Loop.Store.{Loop, TaskRun}

  @day 86_400

  defp gc(root, args),
    do: File.cd!(root, fn -> capture_io(fn -> Mix.Tasks.Lagrange.Loop.run(["gc" | args]) end) end)

  defp branch?(root, b), do: git!(root, ["branch", "--list", b]) != ""

  defp attic(root), do: git!(root, ["for-each-ref", "--format=%(refname)", "refs/loop-attic/"])

  # `systemctl --user is-active <unit>` answers active for the live unit only.
  defp fake_systemctl!(dir) do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)
    path = Path.join(bin, "systemctl")

    File.write!(path, """
    #!/bin/sh
    case "$*" in
      *lagrange-loop-live.service*) echo active; exit 0 ;;
      *) echo inactive; exit 3 ;;
    esac
    """)

    File.chmod!(path, 0o755)
    old = System.get_env("PATH")
    System.put_env("PATH", bin <> ":" <> old)
    on_exit(fn -> System.put_env("PATH", old) end)
  end

  # An unmerged worktree on `branch` whose every sign of life is `days` old
  # and that holds one uncommitted file.
  defp old_worktree!(root, dir, branch, days) do
    wt = Path.join(dir, "wt-" <> String.replace(branch, "/", "-"))
    then = System.os_time(:second) - days * @day
    date = DateTime.from_unix!(then) |> DateTime.to_iso8601()
    git!(root, ["worktree", "add", "-q", "-b", branch, wt, "main"])
    write!(wt, "lib/old.ex", "old")
    git!(wt, ["add", "-A"])

    git!(wt, ["commit", "-q", "-m", "old work"], [
      {"GIT_COMMITTER_DATE", date},
      {"GIT_AUTHOR_DATE", date}
    ])

    write!(wt, "notes.txt", "draft")
    index = git!(wt, ["rev-parse", "--path-format=absolute", "--git-path", "index"])

    for p <- [Path.join(wt, "notes.txt"), Path.join(wt, "lib/old.ex"), index, wt],
        do: File.touch!(p, then)

    wt
  end

  defp loop!(root, wt, owner, outcome) do
    loop =
      Ash.create!(
        Loop,
        %{repo_root: root, changes: ["c"], base: "main", kind: "code", owner: owner},
        action: :start
      )

    loop = Ash.update!(loop, %{worktree: wt}, action: :place)
    if outcome, do: Ash.update!(loop, %{outcome: outcome}, action: :finish), else: loop
  end

  @tag scenario: "coding-loop/FR-353/S1"
  test "a loop whose unit is active is live though its owner is no pid", %{dir: dir} do
    fake_systemctl!(dir)
    root = repo!(dir, %{})
    wt = old_worktree!(root, dir, "loop/x", 5)
    l = loop!(root, wt, "lagrange-loop-live.service", nil)

    out = gc(root, ["--dry-run"])
    refute out =~ "interrupted"
    refute out =~ "worktree"

    gc(root, [])
    assert File.dir?(wt)
    assert branch?(root, "loop/x")
    assert attic(root) == ""
    assert Ash.get!(Loop, l.id).outcome == nil
  end

  test "a loop whose unit is inactive is interrupted", %{dir: dir} do
    fake_systemctl!(dir)
    root = repo!(dir, %{})
    wt = old_worktree!(root, dir, "loop/x", 1)
    l = loop!(root, wt, "lagrange-loop-gone.service", nil)

    out = gc(root, ["--dry-run"])
    assert out =~ "interrupted: loop #{l.id}"
  end

  @tag scenario: "coding-loop/FR-353/S2"
  test "an old dirty worktree goes with its file on the attic ref and its branch kept",
       %{dir: dir} do
    root = repo!(dir, %{})
    wt = old_worktree!(root, dir, "loop/x", 4)

    out = gc(root, [])

    assert out =~ "removed worktree #{wt}"
    assert out =~ "refs/loop-attic/loop/x"
    refute File.dir?(wt)
    assert branch?(root, "loop/x")
    assert git!(root, ["show", "refs/loop-attic/loop/x:notes.txt"]) == "draft"
    assert git!(root, ["show", "refs/loop-attic/loop/x:lib/old.ex"]) == "old"
  end

  test "a worktree younger than worktree_ttl_days stays", %{dir: dir} do
    root = repo!(dir, %{})
    wt = old_worktree!(root, dir, "loop/x", 2)

    gc(root, [])

    assert File.dir?(wt)
    assert attic(root) == ""
  end

  test "worktree_ttl_days of the loop section moves the age", %{dir: dir} do
    root = repo!(dir, %{}, config: "[worktree_ttl_days: 1]")
    wt = old_worktree!(root, dir, "loop/x", 2)

    gc(root, [])

    refute File.dir?(wt)
    assert branch?(root, "loop/x")
  end

  @tag scenario: "coding-loop/FR-353/S3"
  test "an old worktree a stalled run uses stays and gets no attic ref", %{dir: dir} do
    root = repo!(dir, %{})
    wt = old_worktree!(root, dir, "plan/c/r1", 5)
    l = loop!(root, wt, System.pid(), nil)

    run =
      Ash.create!(
        TaskRun,
        %{loop_id: l.id, repo_root: root, change: "c", task: "1.1", branch: "plan/c/r1"},
        action: :start
      )

    Ash.update!(run, %{ask: "which sku?"}, action: :stall)
    Ash.update!(l, %{outcome: :failed}, action: :finish)

    out = gc(root, [])

    assert out =~ "parked: run #{String.slice(run.id, 0, 8)}"
    assert File.dir?(wt)
    assert branch?(root, "plan/c/r1")
    assert attic(root) == ""
  end
end
