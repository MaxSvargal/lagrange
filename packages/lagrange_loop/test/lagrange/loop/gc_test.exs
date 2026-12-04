# protects: coding-loop/FR-026 gc removes what ended runs left and keeps parked, live and interrupted runs and a person's branches
defmodule Lagrange.Loop.GcTest do
  use Lagrange.Loop.Case, async: true

  import ExUnit.CaptureIO

  alias Lagrange.Loop.Store.Loop

  defp run!(root, dir, change, outcome, opts \\ []) do
    loop =
      Ash.create!(
        Loop,
        %{
          repo_root: root,
          changes: [change],
          base: "main",
          kind: "code",
          owner: Keyword.get(opts, :owner, System.pid())
        },
        action: :start
      )

    run = String.slice(loop.id, 0, 8)
    wt = Path.join(dir, "wt-" <> change)
    branch = "loop/#{change}/#{run}"
    git!(root, ["worktree", "add", "-q", "-b", branch, wt, "main"])

    if Keyword.get(opts, :commit, true) do
      File.write!(Path.join(wt, "lib/#{change}.ex"), change)
      git!(wt, ["add", "-A"])
      git!(wt, ["commit", "-q", "-m", "#{change}: task 1.1"])
    end

    if opts[:merge], do: git!(root, ["merge", "-q", "--no-ff", "-m", change, branch])

    loop = Ash.update!(loop, %{worktree: wt}, action: :place)
    loop = if outcome, do: Ash.update!(loop, %{outcome: outcome}, action: :finish), else: loop
    %{loop: loop, wt: wt, branch: branch}
  end

  defp gc(root, args),
    do: capture_io(fn -> Mix.Tasks.Lagrange.Loop.command(["gc" | args], root: root) end)

  defp branch?(root, b), do: git!(root, ["branch", "--list", b]) != ""

  test "coding-loop/FR-026/S2 gc removes the merged run and keeps a parked run and a person's branch",
       %{dir: dir} do
    root = repo!(dir, %{})
    merged = run!(root, dir, "c", :converged, merge: true)
    parked = run!(root, dir, "d", :waiting)

    Lagrange.Loop.Store.TaskRun
    |> Ash.create!(
      %{
        loop_id: parked.loop.id,
        repo_root: root,
        change: "d",
        task: "1.1",
        branch: parked.branch
      },
      action: :start
    )
    |> Ash.update!(%{ask: "which key?", ref: "refs/loop/d/1.1"}, action: :park)

    git!(root, ["branch", "fix-x", "main"])

    out = gc(root, [])

    assert out =~ "removed worktree"
    refute File.dir?(merged.wt)
    refute branch?(root, merged.branch)
    assert File.dir?(parked.wt)
    assert branch?(root, parked.branch)
    assert branch?(root, "fix-x")
    assert git!(root, ["branch", "--show-current"]) == "main"
  end

  test "coding-loop/FR-026/S3 gc --dry-run names a run whose runner died and removes nothing",
       %{dir: dir} do
    root = repo!(dir, %{})
    merged = run!(root, dir, "c", :converged, merge: true)
    dead = run!(root, dir, "e", nil, owner: "999999", commit: false)

    out = gc(root, ["--dry-run"])

    assert out =~ "interrupted: loop #{dead.loop.id}"
    assert out =~ "would remove branch #{merged.branch}"
    refute out =~ dead.branch
    assert File.dir?(merged.wt) and File.dir?(dead.wt)
    assert branch?(root, merged.branch) and branch?(root, dead.branch)
  end
end
