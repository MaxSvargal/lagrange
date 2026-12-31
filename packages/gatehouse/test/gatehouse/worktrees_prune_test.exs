# protects: Gatehouse.Worktrees.Prune is the one place that removes lane worktrees, and :only narrows what the judgment of testing/FR-1060 allows, never widens it (testing/FR-1340, testing/FR-1341, testing/FR-1342)
defmodule Gatehouse.WorktreesPruneTest do
  use ExUnit.Case, async: true

  alias Gatehouse.{Config, GitFixture}
  alias Gatehouse.Worktrees.Prune

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    repo = Path.join(dir, "repo")
    File.mkdir_p!(repo)
    GitFixture.repo!(repo, %{"a.txt" => "a\n", ".gitignore" => "/_build/\n"})
    Config.put_scoped(:root, repo)
    {:ok, repo: repo, lanes: Path.join(dir, "lanes")}
  end

  defp lane!(repo, lanes, name) do
    path = Path.join(lanes, name)
    GitFixture.git!(repo, ["worktree", "add", "-q", "-b", name, path])
    GitFixture.put!(path, "#{name}.txt", name)
    GitFixture.commit!(path, name)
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

  defp quiet(root, opts), do: Prune.run(root, [{:report, fn _ -> :ok end} | opts])

  test "only limits the removal to the named branches", %{repo: repo, lanes: lanes} do
    one = lane!(repo, lanes, "one")
    two = lane!(repo, lanes, "two")
    land!(repo, "one")
    land!(repo, "two")

    result = quiet(repo, only: ["one"])

    refute File.exists?(one)
    assert File.exists?(two)
    assert result.removed == [one]
  end

  @tag scenario: "coding-loop/FR-12300/S3"
  test "coding-loop/FR-12300/S3 a clean slot of a loop's pool on a landed branch is kept", %{
    repo: repo,
    lanes: lanes
  } do
    slot = lane!(repo, lanes, "slot")
    land!(repo, "slot")
    File.write!(Path.join(lanes, "POOL"), "")

    assert %{removed: [], kept: kept} = quiet(repo, [])
    assert {slot, "a slot of a loop's pool"} in kept
    assert File.exists?(slot)
  end

  test "only never removes an unclean or an unmerged worktree", %{repo: repo, lanes: lanes} do
    unclean = lane!(repo, lanes, "unclean")
    unmerged = lane!(repo, lanes, "unmerged")
    land!(repo, "unclean")
    GitFixture.put!(unclean, "new.txt", "n")

    result = quiet(repo, only: ["unclean", "unmerged"])

    assert File.exists?(unclean)
    assert File.exists?(unmerged)
    assert result.removed == []

    assert Enum.any?(result.kept, fn {path, reason} -> path == unclean and reason =~ "unclean" end)

    assert Enum.any?(result.kept, fn {path, reason} ->
             path == unmerged and reason =~ "not on the base"
           end)
  end

  @tag scenario: "landing/FR-007/S1"
  test "a landed lane's build copy of another account goes as that account; an unlanded one stays",
       %{repo: repo, lanes: lanes, tmp_dir: dir} do
    landed = lane!(repo, lanes, "landed")
    open = lane!(repo, lanes, "open")
    land!(repo, "landed")

    # Another account's copy: a file this account cannot delete, as its parent is not writable.
    for lane <- [landed, open] do
      GitFixture.put!(lane, "_build/as-other/lib/x.beam", "x")
      File.chmod!(Path.join(lane, "_build/as-other/lib"), 0o555)
    end

    on_exit(fn -> System.cmd("chmod", ["-R", "u+w", lanes]) end)

    helper = Path.join(dir, "lagrange-as")
    File.write!(helper, ~s|#!/bin/sh\nchmod u+w "$(dirname "$5")"\nshift\nexec "$@"\n|)
    File.chmod!(helper, 0o755)
    removal = [helper: helper, sudo: nil, owner_of: fn _path -> "other" end]

    result = quiet(repo, only: ["landed", "open"], removal: removal)

    assert result.removed == [landed]
    refute File.exists?(landed)
    assert File.exists?(Path.join(open, "_build/as-other/lib/x.beam"))
  end

  test "a dry run removes nothing and reports the bytes", %{repo: repo, lanes: lanes} do
    one = lane!(repo, lanes, "one")
    land!(repo, "one")

    result = quiet(repo, dry_run: true)

    assert File.exists?(one)
    assert result.removed == [one]
    assert result.freed > 0
  end

  defp landed!(repo, lanes, name) do
    path = lane!(repo, lanes, name)
    land!(repo, name)
    path
  end

  defp lines(root, opts) do
    test = self()
    result = Prune.run(root, [{:report, &send(test, {:line, &1})} | opts])
    {result, received([])}
  end

  defp received(acc) do
    receive do
      {:line, line} -> received([line | acc])
    after
      0 -> Enum.reverse(acc)
    end
  end

  @tag scenario: "testing/FR-12283/S1"
  test "a spent budget leaves the rest, names how many and starts there next time", %{
    repo: repo,
    lanes: lanes
  } do
    open = lane!(repo, lanes, "a")
    b = landed!(repo, lanes, "b")
    c = landed!(repo, lanes, "c")
    cursor = Path.join(repo, ".git/gatehouse-prune-cursor")

    {%{removed: []}, out} = lines(repo, budget_ms: 0)
    assert "2 worktrees left for the next run (time budget of 0 ms reached)" in out
    assert File.read!(cursor) == open

    assert {%{removed: [^b]}, _} = lines(repo, budget_ms: 0)
    assert {%{removed: [^c]}, _} = lines(repo, budget_ms: 0)
    assert File.exists?(open)

    lines(repo, budget_ms: 60_000)
    refute File.exists?(cursor)
  end

  test "a dry run keeps no place", %{repo: repo, lanes: lanes} do
    lane!(repo, lanes, "a")
    lane!(repo, lanes, "b")

    lines(repo, budget_ms: 0, dry_run: true)

    refute File.exists?(Path.join(repo, ".git/gatehouse-prune-cursor"))
  end

  @tag scenario: "testing/FR-12283/S2"
  test "each worktree is judged after the one before it is reported", %{
    repo: repo,
    lanes: lanes
  } do
    one = landed!(repo, lanes, "one")
    two = landed!(repo, lanes, "two")

    report = fn line ->
      if String.starts_with?(line, "removed #{one}"), do: GitFixture.put!(two, "new.txt", "n")
    end

    assert %{removed: [^one], kept: kept} = Prune.run(repo, report: report)
    assert {two, "unclean: new.txt"} in kept
  end

  @tag scenario: "testing/FR-12283/S3"
  test "one listing of the base and of the branches serves every lane", %{
    repo: repo,
    lanes: lanes,
    tmp_dir: dir
  } do
    for name <- ~w(one two three), do: landed!(repo, lanes, name)
    log = Path.join(dir, "git.log")
    git = Path.join(dir, "git")
    File.write!(git, ~s|#!/bin/sh\necho "$1" >> #{log}\nexec git "$@"\n|)
    File.chmod!(git, 0o755)
    Config.put_scoped(:git, git)

    assert %{removed: [_, _, _]} = quiet(repo, [])

    calls = log |> File.read!() |> String.split("\n")
    assert Enum.count(calls, &(&1 == "rev-list")) == 1
    assert Enum.count(calls, &(&1 == "for-each-ref")) == 1
    refute "merge-base" in calls
  end

  @tag scenario: "testing/FR-12283/S4"
  test "untracked build output is not work and goes with a landed lane", %{repo: repo} = ctx do
    GitFixture.put!(repo, "packages/g/mix.exs", "x")
    GitFixture.commit!(repo, "package")
    built = landed!(repo, ctx.lanes, "built")
    dirty = landed!(repo, ctx.lanes, "dirty")
    for lane <- [built, dirty], do: GitFixture.put!(lane, "packages/g/_build/x.beam", "x")
    GitFixture.put!(dirty, "packages/g/new.ex", "n")

    result = quiet(repo, [])

    assert result.removed == [built]
    assert {dirty, "unclean: packages/g/new.ex"} in result.kept
    assert File.exists?(Path.join(dirty, "packages/g/_build/x.beam"))
  end

  # The test's own files stand for another account's when `:identity` names another uid.
  defp stranger(dir) do
    helper = Path.join(dir, "no-helper")
    File.write!(helper, "#!/bin/sh\necho \"$@\" >> #{dir}/helper.log\nexit 1\n")
    File.chmod!(helper, 0o755)
    {:ok, %{gid: gid}} = File.stat(dir)
    [helper: helper, sudo: nil, identity: {999_999, [gid]}, owner_of: fn _ -> "other" end]
  end

  @tag scenario: "testing/FR-12283/S5"
  test "another account's files in directories this account may write keep no lane", ctx do
    lane = landed!(ctx.repo, ctx.lanes, "shared")
    GitFixture.put!(lane, "_build/x.beam", "x")
    {_, 0} = System.cmd("chmod", ["-R", "g+w", lane])

    assert %{removed: [^lane]} = quiet(ctx.repo, removal: stranger(ctx.tmp_dir))
    refute File.exists?(lane)
    refute File.exists?(Path.join(ctx.tmp_dir, "helper.log"))
  end

  @tag scenario: "testing/FR-12283/S6"
  test "a tracked directory this account may not write keeps the lane whole", ctx do
    GitFixture.put!(ctx.repo, "sealed/s.txt", "s")
    GitFixture.commit!(ctx.repo, "sealed")
    lane = landed!(ctx.repo, ctx.lanes, "sealed")
    GitFixture.put!(lane, "_build/sealed/x.beam", "x")
    for d <- ["sealed", "_build/sealed"], do: File.chmod!(Path.join(lane, d), 0o555)
    on_exit(fn -> System.cmd("chmod", ["-R", "u+w", ctx.lanes]) end)

    result = quiet(ctx.repo, removal: [owner_of: fn _ -> "other" end])

    assert [{^lane, reason}] = Enum.filter(result.kept, &(elem(&1, 0) == lane))
    assert reason == "git refused: files of other accounts: #{Path.join(lane, "sealed")}"
    assert File.exists?(Path.join(lane, "_build/sealed/x.beam"))
  end

  test "Prune is the only module that calls Worktrees.remove/2" do
    callers =
      Path.wildcard(Path.expand("../../../*/lib/**/*.ex", __DIR__))
      |> Enum.filter(&(File.read!(&1) =~ "Worktrees.remove("))
      |> Enum.map(&Path.basename/1)

    assert callers == ["prune.ex"]
  end
end
