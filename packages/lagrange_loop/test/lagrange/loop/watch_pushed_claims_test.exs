defmodule Lagrange.Loop.WatchPushedClaimsTest do
  # protects: an unmerged branch pushed to the mirror that works on a change
  # holds it, so the loop starts nothing on it, with no claim ref written.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.PushedClaims

  defp shared!(dir, root) do
    remote = Path.join(dir, "shared.git")
    git!(dir, ["init", "-b", "main", "-q", "--bare", remote])
    git!(root, ["remote", "add", "server", remote])
    git!(root, ["push", "-q", "server", "main"])
    lane = Path.join(dir, "lane")
    git!(dir, ["clone", "-q", "-o", "server", remote, lane])
    git!(lane, ["config", "user.email", "lane@example.com"])
    git!(lane, ["config", "user.name", "Lane"])
    git!(lane, ["config", "commit.gpgsign", "false"])
    git!(lane, ["checkout", "-q", "-b", "lane/c"])
    lane
  end

  defp tick_c!(lane, hours_ago) do
    path = Path.join(lane, "openspec/changes/c/tasks.md")
    File.write!(path, File.read!(path) <> "\n- [x] 9.9 extra\n")
    date = DateTime.utc_now() |> DateTime.add(-hours_ago * 3600, :second) |> DateTime.to_iso8601()
    git!(lane, ["add", "-A"])

    {_, 0} =
      System.cmd("git", ["commit", "-q", "-m", "tick"],
        cd: lane,
        env: [{"GIT_COMMITTER_DATE", date}, {"GIT_AUTHOR_DATE", date}]
      )

    git!(lane, ["push", "-q", "server", "lane/c"])
  end

  defp commit_task!(lane, change, text \\ "- [x] 1.1 done\n") do
    File.write!(Path.join(lane, "openspec/changes/#{change}/tasks.md"), text)
    git!(lane, ["commit", "-q", "-am", "#{change} done"])
    lane |> git!(["rev-parse", "HEAD"]) |> String.trim()
  end

  @tag scenario: "coding-loop/FR-613/S1"
  test "a pushed lane holds its change", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})
    lane = shared!(dir, root)
    tick_c!(lane, 1)

    decision = tick(root)

    assert decision.start == []
    assert [{"c", reason}] = decision.waiting
    assert reason =~ "lane/c"
    assert reason =~ "pushed"
    assert Lagrange.Loop.Claims.read(root) == %{}
  end

  @tag scenario: "coding-loop/FR-613/S2"
  test "a merged or stale branch holds nothing", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})
    lane = shared!(dir, root)
    tick_c!(lane, 7)
    assert tick(root).start == [["c"]]

    tick_c!(lane, 1)
    assert %{"c" => _} = PushedClaims.read(root)
    git!(lane, ["push", "-q", "server", "lane/c:main"])
    assert PushedClaims.read(root) == %{}
  end

  @tag scenario: "coding-loop/FR-613/S4"
  test "a branch whose commits main holds by patch or by a Progress line holds nothing", %{
    dir: dir
  } do
    root = repo!(dir, %{"c" => planned()})
    lane = shared!(dir, root)
    tick_c!(lane, 1)
    picked = git!(lane, ["rev-parse", "HEAD"])
    assert %{"c" => _} = PushedClaims.read(root)

    git!(lane, ["checkout", "-q", "-b", "land", "server/main"])
    git!(lane, ["commit", "-q", "--allow-empty", "-m", "elsewhere"])
    git!(lane, ["cherry-pick", picked])
    git!(lane, ["push", "-q", "server", "land:main"])
    assert PushedClaims.read(root) == %{}

    git!(lane, ["checkout", "-q", "lane/c"])
    File.write!(Path.join(lane, "notes.md"), "part of 9.9\n")
    git!(lane, ["add", "-A"])
    git!(lane, ["commit", "-q", "-m", "part"])
    part = git!(lane, ["rev-parse", "HEAD"])
    git!(lane, ["push", "-q", "server", "lane/c"])
    assert %{"c" => _} = PushedClaims.read(root)

    git!(lane, ["checkout", "-q", "land"])
    path = Path.join(lane, "openspec/changes/c/tasks.md")
    File.write!(path, File.read!(path) <> "  Progress: #{String.slice(part, 0, 12)}\n")
    git!(lane, ["commit", "-q", "-am", "progress"])
    git!(lane, ["push", "-q", "server", "land:main"])
    assert PushedClaims.read(root) == %{}
  end

  @tag scenario: "coding-loop/FR-613/S5"
  test "a branch that merged main holds only its own changes, and nothing once they are picked",
       %{dir: dir} do
    root = repo!(dir, %{"c" => planned(), "d" => planned(), "e" => planned()})
    lane = shared!(dir, root)
    git!(lane, ["checkout", "-q", "-b", "land"])
    landed = commit_task!(lane, "d")

    git!(lane, ["checkout", "-q", "lane/c"])
    first = commit_task!(lane, "c")
    git!(lane, ["merge", "-q", "--no-ff", "-m", "merge main", landed])
    own = commit_task!(lane, "e")
    git!(lane, ["push", "-q", "server", "lane/c"])

    # `main` merges the lane's first commit beside its own: two merge bases.
    git!(lane, ["checkout", "-q", "land"])
    git!(lane, ["merge", "-q", "--no-ff", "-m", "merge c", first])
    git!(lane, ["push", "-q", "server", "land:main"])
    assert [_, _] = lane |> git!(["merge-base", "--all", "land", own]) |> String.split()
    assert PushedClaims.read(root) == %{"e" => "lane/c, pushed"}

    # `main` rewrites the picked line, so a merge of the tip would conflict.
    git!(lane, ["cherry-pick", own])
    commit_task!(lane, "e", "- [x] 1.1 done, and measured\n")
    git!(lane, ["push", "-q", "server", "land:main"])
    assert PushedClaims.read(root) == %{}
  end

  @tag scenario: "coding-loop/FR-613/S3"
  test "a branch is read once per tip", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})
    lane = shared!(dir, root)
    tick_c!(lane, 1)
    test = self()

    diff = fn r, tip, ref ->
      send(test, :diffed)
      PushedClaims.changes(r, tip, ref)
    end

    for _ <- 1..3, do: assert(%{"c" => _} = PushedClaims.read(root, diff: diff))

    assert_received :diffed
    refute_received :diffed
  end
end
