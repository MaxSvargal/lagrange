defmodule Mix.Tasks.GatehouseLanesPruneTest do
  @moduledoc "`testing/FR-1060` S1 to S7: the prune removes only finished, clean lane worktrees."
  use ExUnit.Case, async: true

  alias Gatehouse.{Config, GitFixture}
  alias Mix.Tasks.Gatehouse.Lanes.Prune

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @gib 1024 * 1024 * 1024

  setup %{tmp_dir: dir} do
    repo = Path.join(dir, "repo")
    File.mkdir_p!(repo)
    GitFixture.repo!(repo, %{"a.txt" => "a\n", ".gitignore" => "/_build/\n"})
    Config.put_scoped(:root, repo)
    Config.put_scoped(:disk_free_bytes, 40 * @gib)

    {:ok, repo: repo, lanes: Path.join(dir, "lanes")}
  end

  defp lane!(repo, lanes, name, opts \\ []) do
    path = Path.join(lanes, name)
    GitFixture.git!(repo, ["worktree", "add", "-q", "-b", name, path])

    if Keyword.get(opts, :commit, true) do
      GitFixture.put!(path, "#{name}.txt", name)
      GitFixture.commit!(path, name)
    end

    GitFixture.put!(path, "_build/out", String.duplicate("x", 4096))
    path
  end

  defp land!(repo, name) do
    GitFixture.git!(repo, [
      "-c",
      "user.name=t",
      "-c",
      "user.email=t@t",
      "merge",
      "-q",
      "--no-ff",
      "-m",
      "land #{name}",
      name
    ])
  end

  defp output(acc \\ []) do
    receive do
      {:mix_shell, :info, [text]} -> output([text | acc])
    after
      0 -> acc |> Enum.reverse() |> Enum.join("\n")
    end
  end

  defp branches(repo), do: GitFixture.git!(repo, ["branch", "--format=%(refname:short)"])

  @tag scenario: "testing/FR-1060/S1"
  test "a landed clean lane goes with its branch", %{repo: repo, lanes: lanes} do
    path = lane!(repo, lanes, "landed")
    land!(repo, "landed")

    Prune.run([])

    refute File.exists?(path)
    refute branches(repo) =~ "landed"

    assert output() =~
             ~r/removed #{Regex.escape(path)} \(\d+ KiB|MiB\)|removed #{Regex.escape(path)}/

    assert File.dir?(repo)
  end

  @tag scenario: "testing/FR-1060/S1"
  test "a cherry-picked lane goes, its branch stays because git does not see it merged", %{
    repo: repo,
    lanes: lanes
  } do
    path = lane!(repo, lanes, "picked")
    GitFixture.put!(repo, "b.txt", "b")
    GitFixture.commit!(repo, "base moves")
    GitFixture.git!(repo, ["-c", "user.name=t", "-c", "user.email=t@t", "cherry-pick", "picked"])
    Prune.run([])
    Prune.run([])

    refute File.exists?(path)
    assert branches(repo) =~ "picked"
    assert output() =~ "branch picked kept"
  end

  @tag scenario: "testing/FR-1060/S8"
  test "a lane merged into the remote-tracking base goes though local main is stale", %{
    repo: repo,
    lanes: lanes
  } do
    landed = lane!(repo, lanes, "landed")
    dirty = lane!(repo, lanes, "dirty")
    ahead = lane!(repo, lanes, "ahead")
    land!(repo, "landed")
    land!(repo, "dirty")
    GitFixture.put!(dirty, "new.txt", "n")
    GitFixture.git!(repo, ["update-ref", "refs/remotes/origin/main", "main"])
    GitFixture.git!(repo, ["reset", "-q", "--hard", "main~2"])

    Prune.run([])

    refute File.exists?(landed)
    assert File.exists?(Path.join(dirty, "new.txt"))
    assert File.dir?(ahead)
    text = output()
    assert text =~ ~r/keep #{Regex.escape(dirty)}: unclean/
    assert text =~ "keep #{ahead}: not on the base"
  end

  @tag scenario: "testing/FR-1060/S2"
  test "uncommitted work keeps the worktree", %{repo: repo, lanes: lanes} do
    modified = lane!(repo, lanes, "modified")
    untracked = lane!(repo, lanes, "untracked")
    land!(repo, "modified")
    land!(repo, "untracked")
    GitFixture.put!(modified, "a.txt", "changed\n")
    GitFixture.put!(untracked, "new.txt", "n")

    Prune.run([])

    assert File.read!(Path.join(modified, "a.txt")) == "changed\n"
    assert File.exists?(Path.join(untracked, "new.txt"))
    text = output()
    assert text =~ ~r/keep #{Regex.escape(modified)}: unclean: .*a\.txt/
    assert text =~ ~r/keep #{Regex.escape(untracked)}: unclean: .*new\.txt/
  end

  @tag scenario: "testing/FR-1060/S3"
  test "a commit the base lacks keeps the worktree", %{repo: repo, lanes: lanes} do
    path = lane!(repo, lanes, "ahead")

    Prune.run([])

    assert File.dir?(path)
    assert branches(repo) =~ "ahead"
    assert output() =~ "keep #{path}: not on the base"
  end

  @tag scenario: "testing/FR-1060/S4"
  test "a lane just cut is kept after the base moves on", %{repo: repo, lanes: lanes} do
    path = lane!(repo, lanes, "fresh", commit: false)
    GitFixture.put!(repo, "b.txt", "b")
    GitFixture.commit!(repo, "base moves")

    Prune.run([])

    assert File.dir?(path)
    assert branches(repo) =~ "fresh"
    assert output() =~ "keep #{path}: no work of its own yet"
  end

  @tag scenario: "testing/FR-1060/S5"
  test "a dry run names the path and changes nothing", %{repo: repo, lanes: lanes} do
    path = lane!(repo, lanes, "landed")
    land!(repo, "landed")
    before = snapshot(repo, path)

    Prune.run(["--dry-run"])

    assert snapshot(repo, path) == before
    text = output()
    assert text =~ ~r/would remove #{Regex.escape(path)} \(/
    assert text =~ "would free"
  end

  defp snapshot(repo, path) do
    {du, 0} = System.cmd("du", ["-sk", path])

    {GitFixture.git!(repo, ["status", "--porcelain"]),
     GitFixture.git!(repo, ["worktree", "list"]), GitFixture.git!(repo, ["branch"]), du}
  end

  @tag scenario: "testing/FR-1060/S6"
  test "never the main checkout, the current directory or a locked worktree", %{
    repo: repo,
    lanes: lanes
  } do
    here = lane!(repo, lanes, "here")
    locked = lane!(repo, lanes, "locked")
    land!(repo, "here")
    land!(repo, "locked")
    GitFixture.git!(repo, ["worktree", "lock", locked])
    Config.put_scoped(:root, here)

    Prune.run([])

    assert File.dir?(repo) and File.dir?(here) and File.dir?(locked)
    text = output()
    assert text =~ ~r/keep .*repo: the main checkout/
    assert text =~ "keep #{here}: the current directory"
    assert text =~ "keep #{locked}: locked"
  end

  @tag scenario: "testing/FR-1060/S7"
  test "a worktree dirty after the listing is refused by git, never forced", %{
    repo: repo,
    lanes: lanes,
    tmp_dir: dir
  } do
    path = lane!(repo, lanes, "late")
    land!(repo, "late")
    log = Path.join(dir, "git.log")
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)

    File.write!(Path.join(bin, "git"), """
    #!/bin/sh
    echo "$@" >> #{log}
    if [ "$1" = worktree ] && [ "$2" = remove ]; then echo late > "$3/late.txt"; fi
    exec #{System.find_executable("git")} "$@"
    """)

    File.chmod!(Path.join(bin, "git"), 0o755)
    Config.put_scoped(:git, Path.join(bin, "git"))

    Prune.run([])

    calls = File.read!(log)
    assert calls =~ "worktree remove"
    refute calls =~ "--force"
    refute calls =~ ~r/(^|\s)-D(\s|$)/
    assert File.exists?(Path.join(path, "late.txt"))
    assert output() =~ ~r/kept #{Regex.escape(path)}: git refused/
  end

  @tag scenario: "testing/FR-12283/S9"
  test "the budget of the environment bounds a run, which still succeeds", %{
    repo: repo,
    lanes: lanes,
    tmp_dir: dir
  } do
    for name <- ~w(a b) do
      lane!(repo, lanes, name)
      land!(repo, name)
    end

    git = Path.join(dir, "git")

    File.write!(git, """
    #!/bin/sh
    if [ "$1" = status ]; then sleep 1.2; fi
    exec #{System.find_executable("git")} "$@"
    """)

    File.chmod!(git, 0o755)
    Config.put_scoped(:git, git)
    Config.put_scoped(:env, %{"GATEHOUSE_PRUNE_BUDGET_SECONDS" => "1"})

    Prune.run([])

    refute File.exists?(Path.join(lanes, "a"))
    assert File.exists?(Path.join(lanes, "b"))
    assert output() =~ "1 worktrees left for the next run (time budget of 1000 ms reached)"
  end
end
