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

  test "Prune is the only module that calls Worktrees.remove/2" do
    callers =
      Path.wildcard(Path.expand("../../../*/lib/**/*.ex", __DIR__))
      |> Enum.filter(&(File.read!(&1) =~ "Worktrees.remove("))
      |> Enum.map(&Path.basename/1)

    assert callers == ["prune.ex"]
  end
end
