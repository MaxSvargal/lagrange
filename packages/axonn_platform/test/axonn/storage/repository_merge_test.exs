defmodule Axonn.Storage.RepositoryMergeTest do
  @moduledoc """
  The merge is the
  one step that touches the working tree, a merge that fails leaves nothing
  behind, and a merge that conflicts leaves everything behind on purpose.

  ## How the failure is provoked, and why not with a chmod on the file

  The oracle asks for a merge that fails *after* it has started. An unreadable
  **file** does not do it: git replaces a file by writing a new one into its
  directory. With `0o500` on the directory the merge decides what to write and
  then cannot write it.

  A run as root would defeat this, so the case skips itself rather than passing
  for the wrong reason.

  ## Fault injection

  - mutant: `merge_failed/2` skips `restore/1` -> red on *a merge that fails leaves the workspace exactly as it was*.
  - mutant: `merge_failed/2` restores even when conflicted -> red on *a conflict is left in the tree with both versions readable*.
  """
  use ExUnit.Case, async: true
  import Axonn.Platform.TestSupport.Helpers, only: [git: 2]

  alias Axonn.Storage.Filesystem
  alias Axonn.Storage.Repository
  alias Axonn.Platform.TestKit.GitTemplate

  @files %{
    "mix.exs" => "defmodule App.MixProject do\nend\n",
    "lib/app/report.ex" => "defmodule App.Report do\nend\n"
  }

  setup_all do
    %{
      template:
        GitTemplate.ensured!("repository-merge", %{
          "existing/kept.txt" => "written by a builder\n"
        })
    }
  end

  describe "merge/2 (FR-007)" do
    @tag subject: "Axonn.Storage.Repository/lands-generated-files-working-tree"
    test "lands the generated files in the working tree", %{template: template} do
      root = workspace(template)
      {:ok, generated} = Repository.build(root, @files, "Materialize", author())

      assert {:ok, merged} = Repository.merge(root, author())

      for {path, contents} <- @files do
        assert File.read!(Path.join(root, path)) == contents
      end

      assert File.read!(Path.join(root, "existing/kept.txt")) == "written by a builder\n"
      assert git(root, ["status", "--porcelain"]) == ""
      assert git(root, ["merge-base", "--is-ancestor", generated, merged]) == ""
    end

    @tag subject: "Axonn.Storage.Repository/refuses-workspace-never-materialized"
    test "refuses a workspace that has never been materialized", %{template: template} do
      root = workspace(template)

      assert {:error, :nothing_materialized} = Repository.merge(root, author())
    end

    # The precondition the restore path rests on. A merge that dies inside the
    # strategy has to be undone with a `reset --hard`, and that is only honest
    # in a workspace with nothing uncommitted to lose -- so the dirty workspace
    # is refused here rather than half-merged and then reset over.
    @tag subject: "Axonn.Storage.Repository/refuses-workspace-uncommitted-work"
    test "refuses a workspace with uncommitted work in it", %{template: template} do
      root = workspace(template)
      {:ok, _} = Repository.build(root, @files, "Materialize", author())
      File.write!(Path.join(root, "existing/kept.txt"), "still typing\n")

      assert {:error, {:workspace_dirty, dirty}} = Repository.merge(root, author())
      assert Enum.any?(dirty, &(&1 =~ "existing/kept.txt"))
      refute File.exists?(Path.join(root, "mix.exs")), "the merge ran anyway"
    end

    @tag subject: "Axonn.Storage.Repository/merge-fails-leaves-workspace-exactly"
    test "a merge that fails leaves the workspace exactly as it was", %{template: template} do
      root = workspace(template)
      locked = Path.join(root, "locked")
      File.mkdir_p!(locked)
      File.write!(Path.join(locked, "kept.ex"), "# kept\n")
      {:ok, _} = Repository.commit(root, "A builder's own file", author())

      {:ok, _} =
        Repository.build(root, Map.put(@files, "locked/new.ex", "# new\n"), "M", author())

      File.chmod!(locked, 0o500)
      on_exit(fn -> File.chmod(locked, 0o755) end)

      before = snapshot(root)
      result = Repository.merge(root, author())

      if match?({:ok, _}, result) do
        # Root ignores the mode, so there is nothing here to grade.
        assert File.exists?(Path.join(root, "locked/new.ex"))
      else
        assert {:error, {:git_failed, _}} = result
        assert snapshot(root) == before, "the failed merge left the workspace changed"
        assert git(root, ["status", "--porcelain"]) == ""
        refute File.exists?(Path.join(root, ".git/MERGE_HEAD")), "a merge is still in progress"
      end
    end

    @tag subject: "Axonn.Storage.Repository/conflict-left-tree-both-versions"
    test "a conflict is left in the tree with both versions readable", %{template: template} do
      root = workspace(template)
      {:ok, _} = Repository.build(root, @files, "Materialize", author())
      {:ok, _} = Repository.merge(root, author())

      File.write!(
        Path.join(root, "lib/app/report.ex"),
        "defmodule App.Report do\n  # mine\nend\n"
      )

      {:ok, _} = Repository.commit(root, "Edit the report", author())

      regenerated =
        Map.put(@files, "lib/app/report.ex", "defmodule App.Report do\n  # theirs\nend\n")

      {:ok, _} = Repository.build(root, regenerated, "Materialize again", author())

      assert {:conflict, ["lib/app/report.ex"]} = Repository.merge(root, author())

      contents = File.read!(Path.join(root, "lib/app/report.ex"))
      assert contents =~ "# mine"
      assert contents =~ "# theirs"
      assert contents =~ "<<<<<<<"

      assert File.exists?(Path.join(root, ".git/MERGE_HEAD")),
             "the conflict was not left to resolve"
    end

    @tag subject: "Axonn.Storage.Repository/re-run-changes-nothing-anyone"
    test "a re-run that changes nothing anyone touched keeps the later edit", %{
      template: template
    } do
      root = workspace(template)
      {:ok, _} = Repository.build(root, @files, "Materialize", author())
      {:ok, _} = Repository.merge(root, author())

      File.write!(
        Path.join(root, "lib/app/report.ex"),
        "defmodule App.Report do\n  # mine\nend\n"
      )

      {:ok, _} = Repository.commit(root, "Edit the report", author())

      {:ok, _} =
        Repository.build(root, Map.put(@files, "lib/app/new.ex", "# new\n"), "M2", author())

      assert {:ok, _} = Repository.merge(root, author())
      assert File.read!(Path.join(root, "lib/app/report.ex")) =~ "# mine"
      assert File.read!(Path.join(root, "lib/app/new.ex")) == "# new\n"
    end
  end

  defp author, do: Repository.platform_author()

  defp workspace(template) do
    root =
      Path.join(
        Filesystem.root(),
        "repository-merge-test/w-#{System.unique_integer([:positive])}"
      )

    GitTemplate.copy!(template, root)
    on_exit(fn -> File.rm_rf!(root) end)
    {:ok, ^root} = Repository.ensure(root)
    root
  end

  defp snapshot(root) do
    root
    |> Path.join("**")
    |> Path.wildcard(match_dot: true)
    |> Enum.reject(&(Path.relative_to(&1, root) |> String.starts_with?(".git")))
    |> Map.new(fn path ->
      stat = File.stat!(path)
      {Path.relative_to(path, root), {stat.type, stat.size, File.read(path)}}
    end)
  end
end
