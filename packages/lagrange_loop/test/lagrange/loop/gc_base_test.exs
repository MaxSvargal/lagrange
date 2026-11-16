# protects: coding-loop/FR-352 gc removes every clean worktree on a plan/ or loop/ branch the base holds, whether or not the store records it, keeps unclean and parked ones, and removes other accounts' files only through lagrange-as
defmodule Lagrange.Loop.GcBaseTest do
  use Lagrange.Loop.Case, async: false

  import ExUnit.CaptureIO

  alias Lagrange.Loop.Store.{Loop, TaskRun}

  defp gc(root, args),
    do: File.cd!(root, fn -> capture_io(fn -> Mix.Tasks.Lagrange.Loop.run(["gc" | args]) end) end)

  defp branch?(root, b), do: git!(root, ["branch", "--list", b]) != ""

  defp listed?(root, wt),
    do: git!(root, ["worktree", "list", "--porcelain"]) =~ "worktree #{wt}\n"

  # A worktree on `branch` at the base's head, so the base holds it.
  defp merged_worktree!(root, dir, branch) do
    wt = Path.join(dir, "wt-" <> String.replace(branch, "/", "-"))
    git!(root, ["worktree", "add", "-q", "-b", branch, wt, "main"])
    wt
  end

  # Replaces `Gc.apply/3`'s account switch with a script of the test's own.
  defp removal!(dir, owners, accounts) do
    helper = Path.join(dir, "fake-lagrange-as")

    File.write!(helper, """
    #!/bin/sh
    user=$1
    shift
    echo "$user $*" >> "#{dir}/as.log"
    for last; do :; done
    chmod u+w "$(dirname "$last")"
    exec "$@"
    """)

    File.chmod!(helper, 0o755)

    Application.put_env(:lagrange_loop, :gc_removal,
      helper: helper,
      sudo: nil,
      accounts: accounts,
      owner_of: fn path -> Enum.find_value(owners, "me", fn {p, o} -> if path =~ p, do: o end) end
    )

    on_exit(fn -> Application.delete_env(:lagrange_loop, :gc_removal) end)
    Path.join(dir, "as.log")
  end

  # A file its own account cannot remove: its directory is read-only. The
  # directory is ignored, as a build directory is.
  defp locked_file!(root, wt, name) do
    File.write!(Path.join(root, ".git/info/exclude"), "locked/\n", [:append])
    sub = Path.join(wt, "locked")
    File.mkdir_p!(sub)
    File.write!(Path.join(sub, name), "x")
    File.chmod!(sub, 0o500)
    on_exit(fn -> File.chmod(sub, 0o700) end)
    Path.join(sub, name)
  end

  @tag scenario: "coding-loop/FR-352/S1"
  test "an unrecorded clean worktree the base holds is removed with its branch", %{dir: dir} do
    root = repo!(dir, %{})
    wt = merged_worktree!(root, dir, "loop/x")

    out = gc(root, [])

    assert out =~ "removed worktree #{wt}"
    refute File.dir?(wt)
    refute listed?(root, wt)
    refute branch?(root, "loop/x")
  end

  @tag scenario: "coding-loop/FR-352/S2"
  test "a merged worktree with a modified file stays and gc names it unclean", %{dir: dir} do
    root = repo!(dir, %{})
    wt = merged_worktree!(root, dir, "loop/x")
    File.write!(Path.join(wt, "lib/app.ex"), "changed\n")

    out = gc(root, [])

    assert out =~ "unclean: worktree #{wt}"
    assert File.dir?(wt)
    assert File.read!(Path.join(wt, "lib/app.ex")) == "changed\n"
    assert branch?(root, "loop/x")
  end

  @tag scenario: "coding-loop/FR-352/S3"
  test "a file of a second loop account is removed through lagrange-as", %{dir: dir} do
    root = repo!(dir, %{})
    wt = merged_worktree!(root, dir, "loop/x")
    locked_file!(root, wt, "built.beam")
    log = removal!(dir, [{"locked", "dev2"}], ["dev2"])

    out = gc(root, [])

    assert out =~ "removed worktree #{wt}"
    refute File.dir?(wt)
    refute branch?(root, "loop/x")
    assert File.read!(log) =~ ~r/^dev2 rm -rf -- .*locked\/built\.beam$/m
  end

  @tag scenario: "coding-loop/FR-352/S4"
  test "a root-owned file keeps the worktree whole, is named and gc exits non-zero",
       %{dir: dir} do
    root = repo!(dir, %{})
    wt = merged_worktree!(root, dir, "loop/x")
    file = locked_file!(root, wt, "root.bin")
    log = removal!(dir, [{"locked", "root"}], ["dev2"])

    out =
      capture_io(fn ->
        assert_raise Mix.Error, ~r/could not remove/, fn ->
          File.cd!(root, fn -> Mix.Tasks.Lagrange.Loop.run(["gc"]) end)
        end
      end)

    assert out =~ "cannot remove #{file} (owner root)"
    assert listed?(root, wt)
    assert File.read!(Path.join(wt, "lib/app.ex")) =~ "defmodule App"
    assert File.exists?(file)
    assert branch?(root, "loop/x")
    refute File.exists?(log)
  end

  @tag scenario: "coding-loop/FR-352/S5"
  test "a clean merged worktree of a parked run stays and is listed parked", %{dir: dir} do
    root = repo!(dir, %{})
    wt = merged_worktree!(root, dir, "plan/c/r1")

    loop =
      Ash.create!(
        Loop,
        %{repo_root: root, changes: ["c"], base: "main", kind: "code", owner: System.pid()},
        action: :start
      )

    loop = Ash.update!(loop, %{worktree: wt}, action: :place)

    run =
      Ash.create!(
        TaskRun,
        %{loop_id: loop.id, repo_root: root, change: "c", task: "1.1", branch: "plan/c/r1"},
        action: :start
      )

    Ash.update!(run, %{ask: "which sku?", ref: "refs/loop/r1/1.1"}, action: :park)
    Ash.update!(loop, %{outcome: :failed}, action: :finish)

    out = gc(root, [])

    assert out =~ "parked: run #{String.slice(run.id, 0, 8)} of loop #{loop.id}"
    refute out =~ "removed"
    assert File.dir?(wt)
    assert branch?(root, "plan/c/r1")
  end
end
