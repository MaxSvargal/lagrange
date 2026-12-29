# protects: coding-loop/FR-10012 every unlanded hand-back is listed and an old one
# alerts; plain ExUnit because each case is a git history of a repository and
# its origin, read at a fixed time
defmodule Lagrange.Loop.HandbacksTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Handbacks, Inbox}

  @now 1_800_000_000

  setup %{dir: dir} do
    origin = Path.join(dir, "origin.git")
    root = Path.join(dir, "repo")
    File.mkdir_p!(root)
    git!(dir, ["init", "-q", "--bare", "-b", "main", origin])
    git!(root, ["init", "-q", "-b", "main"])
    git!(root, ["config", "user.email", "t@example.com"])
    git!(root, ["config", "user.name", "t"])
    git!(root, ["config", "commit.gpgsign", "false"])
    write!(root, "README", "r")
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "--no-verify", "-m", "init"])
    git!(root, ["remote", "add", "origin", origin])
    git!(root, ["push", "-q", "-u", "origin", "main"])
    {:ok, root: root}
  end

  defp handback(root, branch, change, minutes_ago) do
    at = [{"GIT_COMMITTER_DATE", "@#{@now - minutes_ago * 60} +0000"}]
    git!(root, ["checkout", "-q", "-b", branch])
    write!(root, "lib/#{Path.basename(branch)}.ex", branch)
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "--no-verify", "-m", "Work\n\nChange: #{change}\nTask: 1.1"], at)
    git!(root, ["push", "-q", "origin", branch])
    git!(root, ["checkout", "-q", "main"])
    git!(root, ["rev-parse", branch]) |> String.trim()
  end

  # guards: coding-loop/FR-10012 a hand-back git did not answer about in time that
  # opens an alert, or closes the one it has.
  test "a hand-back with no answer yet opens no item and keeps an open one", %{
    dir: dir,
    root: root
  } do
    head = handback(root, "lane/fix-1", "fix-it", 45)
    Handbacks.tick(root, [], nil, @now)
    assert [%{reason: reason}] = Inbox.rows(root)

    write!(root, "lib/fix-1.ex", "main's own")
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "--no-verify", "-m", "Main"])
    git!(root, ["push", "-q", "origin", "main"])
    handback(root, "lane/new-1", "new-it", 45)

    git = Path.join(dir, "no-git")
    File.write!(git, "#!/bin/sh\nexit 3\n")
    File.chmod!(git, 0o755)
    Gatehouse.Config.put_scoped(:git, git)

    Handbacks.tick(root, [], nil, @now)
    assert [%{key: "handback:fix-it", reason: ^reason}] = Inbox.rows(root)

    assert ("handback lane/fix-1: #{String.slice(head, 0, 12)}, 45 min old, fix-it, " <>
              "not known yet whether main holds it") in Handbacks.lines(root, @now)
  end

  defp handback_keys(root),
    do: for(i <- Inbox.rows(root), String.starts_with?(i.key || "", "handback:"), do: i.key)

  @tag scenario: "coding-loop/FR-10012/S1"
  test "status lists an unlanded hand-back with its age and its change", %{root: root} do
    head = handback(root, "lane/fix-1", "fix-it", 45)

    assert Handbacks.lines(root, @now) == [
             "handback lane/fix-1: #{String.slice(head, 0, 12)}, 45 min old, fix-it"
           ]

    assert [%{"branch" => "lane/fix-1", "age_s" => 2700, "changes" => ["fix-it"]}] =
             Handbacks.json(root, @now)
  end

  @tag scenario: "coding-loop/FR-10012/S2"
  test "a hand-back older than 30 minutes alerts until main holds it", %{root: root} do
    handback(root, "lane/fix-1", "fix-it", 45)
    handback(root, "lane/new-1", "new-it", 10)

    Handbacks.tick(root, [], nil, @now)
    assert handback_keys(root) == ["handback:fix-it"]

    git!(root, ["merge", "-q", "--ff-only", "lane/fix-1"])
    git!(root, ["push", "-q", "origin", "main"])

    Handbacks.tick(root, [], nil, @now)
    assert handback_keys(root) == []
  end

  @tag scenario: "coding-loop/FR-10012/S3"
  test "a branch without a hand-back in its lane's report alerts nobody", %{root: root, dir: dir} do
    handback(root, "lane/base-1", "fix-it", 45)
    head = handback(root, "lane/fix-1", "new-it", 45)
    reports = Path.join(dir, "reports")
    write!(reports, "fix-1.report", "Findings: none\nfix-1-READY #{head}\n")

    Handbacks.tick(root, [], reports, @now)

    assert handback_keys(root) == ["handback:new-it"]
  end

  @tag scenario: "coding-loop/FR-12295/S6"
  test "the hand-backs of one change are one item naming the newest first", %{root: root} do
    handback(root, "lane/fix-1", "fix-it", 90)
    handback(root, "lane/fix-2", "fix-it", 45)

    Handbacks.tick(root, [], nil, @now)

    assert [%{key: "handback:fix-it", change: "fix-it", reason: reason}] = Inbox.rows(root)
    assert reason =~ ~r/^lane\/fix-2 at .*older and not on main: lane\/fix-1 at /
  end
end
