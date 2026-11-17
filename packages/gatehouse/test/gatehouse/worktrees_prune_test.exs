# protects: Gatehouse.Worktrees.Prune is the one place that removes lane worktrees, and :only narrows what the judgment of testing/FR-1060 allows, never widens it (testing/FR-1340, testing/FR-1341, testing/FR-1342)
defmodule Gatehouse.WorktreesPruneTest do
  # Sync: it sets the gate root.
  use ExUnit.Case, async: false

  alias Gatehouse.{Config, GitFixture}
  alias Gatehouse.Worktrees.Prune

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    repo = Path.join(dir, "repo")
    File.mkdir_p!(repo)
    GitFixture.repo!(repo, %{"a.txt" => "a\n", ".gitignore" => "/_build/\n"})
    Config.put_override(:root, repo)
    on_exit(fn -> Config.delete_override(:root) end)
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
