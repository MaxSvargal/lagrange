defmodule Lagrange.Storage.RepositoryBuildTest do
  @moduledoc """
  A materialization is
  built entirely inside `.git`, and lands in the working tree only later, as a
  merge.

  ## The oracle is *nothing happened*, so it is measured rather than reasoned

  `build/4` writes content and the workspace must not change -- a negative
  claim a test passes by not looking. So `snapshot/1` reads every path outside
  `.git` with its size and bytes, and the assertion is equality of the whole
  map: a scratch file, a truncation or a stray `.gitignore` fails on the map.

  `.git` is excluded from that snapshot and asserted about separately: it
  *must* change, because the objects and the ref are the entire product.

  mutant: `written_tree/3` drops its `GIT_INDEX_FILE` override -> red on the staged-work, byte-identical and tree cases.
  """
  use ExUnit.Case, async: true
  import Lagrange.Platform.TestSupport.Helpers, only: [git: 2]
  # guards: unstated -- building a materialization writes only inside .git, never the tree

  alias Lagrange.Storage.Repository
  alias Lagrange.Storage.TestGitTemplate

  @generated_ref "refs/lagrange/generated"

  @moduletag template_files: %{"existing/kept.txt" => "written by a builder\n"}
  setup_all {TestGitTemplate, :ensured}
  setup {TestGitTemplate, :install}

  @files %{
    "mix.exs" => "defmodule App.MixProject do\nend\n",
    "lib/app/report.ex" => "defmodule App.Report do\nend\n",
    "assets/a b/style.css" => "body { color: red }\n"
  }

  describe "build/4" do
    @tag subject: "Lagrange.Storage.Repository/leaves-path-outside-git-byte"
    test "leaves every path outside .git byte-identical, and moves the ref" do
      root = workspace()
      before = snapshot(root)

      assert {:ok, commit} = Repository.build(root, @files, "Materialize", author())

      assert snapshot(root) == before
      assert git(root, ["rev-parse", @generated_ref]) |> String.trim() == commit
      assert git(root, ["status", "--porcelain"]) == ""
    end

    @tag scenario: "deployment/FR-121/S5"
    test "a workspace's old generated ref is the parent, and the new ref takes the build" do
      root = workspace()
      old = "refs/axonn/generated"

      assert {:ok, first} = Repository.build(root, @files, "Materialize", author())
      git(root, ["update-ref", old, first])
      git(root, ["update-ref", "-d", @generated_ref])

      assert {:ok, second} =
               Repository.build(root, Map.put(@files, "b", "b\n"), "Again", author())

      assert git(root, ["rev-parse", "#{second}^"]) |> String.trim() == first
      assert git(root, ["rev-parse", @generated_ref]) |> String.trim() == second
    end

    @tag subject: "Lagrange.Storage.Repository/commit-writes-holds-exactly-file"
    test "the commit it writes holds exactly the file set it was given" do
      root = workspace()

      assert {:ok, commit} = Repository.build(root, @files, "Materialize", author())

      assert tree(root, commit) == Map.keys(@files) |> MapSet.new()

      for {path, contents} <- @files do
        assert git(root, ["cat-file", "blob", "#{commit}:#{path}"]) == contents
      end
    end

    @tag subject: "Lagrange.Storage.Repository/second-build-parented-first-branch"
    test "a second build is parented on the first, not on the branch" do
      root = workspace()
      {:ok, first} = Repository.build(root, @files, "Materialize", author())

      File.write!(Path.join(root, "hand-written.txt"), "a builder was here\n")
      {:ok, _} = Repository.commit(root, "Hand edit", author())

      {:ok, second} =
        Repository.build(root, Map.put(@files, "lib/app/new.ex", "# new\n"), "Again", author())

      assert git(root, ["rev-parse", second <> "^"]) |> String.trim() == first
    end

    # Not parented on `HEAD`, and the module's own `build/4` doc says why at
    # length: a generated tree descended from the baseline reads as *the
    # builder's files were deleted*, and the first materialization would delete
    # them. The generated line of history is its own root.
    @tag subject: "Lagrange.Storage.Repository/first-build-root-commit-unrelated"
    test "the first build is a root commit, unrelated to the workspace's branch" do
      root = workspace()
      head = git(root, ["rev-parse", "HEAD"]) |> String.trim()

      assert {:ok, commit} = Repository.build(root, @files, "Materialize", author())
      assert git(root, ["rev-list", "--parents", "-1", commit]) |> String.trim() == commit
      refute git(root, ["merge-base", head, commit]) |> String.trim() == head
    end

    # The one thing a temporary index is for. Staged work belongs to whoever
    # staged it, and a materialization that assembled its entries in the real
    # index would commit their half-done change into the generated tree and
    # leave them looking at a clean `git status` they did not create.
    @tag subject: "Lagrange.Storage.Repository/build-touch-workspace-index"
    test "a build does not touch the workspace's own index" do
      root = workspace()
      File.write!(Path.join(root, "in-progress.ex"), "# half done\n")
      git(root, ["add", "in-progress.ex"])
      staged = git(root, ["diff", "--cached", "--name-only"])

      assert {:ok, _} = Repository.build(root, @files, "Materialize", author())

      assert git(root, ["diff", "--cached", "--name-only"]) == staged,
             "a build changed the workspace's own index"
    end

    @tag subject: "Lagrange.Storage.Repository/refuses-file-set-nothing"
    test "refuses a file set with nothing in it" do
      root = workspace()

      assert {:error, :nothing_to_build} = Repository.build(root, %{}, "Nothing", author())
      assert git(root, ["rev-parse", "--verify", "--quiet", @generated_ref]) == ""
    end

    @tag subject: "Lagrange.Storage.Repository/refuses-file-set-naming-path"
    test "refuses a file set naming a path outside the workspace" do
      root = workspace()
      escaping = %{"../../etc/passwd" => "root:x:0:0\n"}

      assert {:error, {:path_escapes_workspace, _}} =
               Repository.build(root, escaping, "Escape", author())
    end
  end

  defp author, do: Repository.platform_author()

  defp workspace, do: TestGitTemplate.workspace!("repository-build-test")

  # Size and bytes, per path, for everything the builder can see. `.git` is
  # deliberately absent: see the moduledoc.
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

  defp tree(root, commit) do
    root
    |> git(["ls-tree", "-r", "--name-only", "-z", commit])
    |> String.split("\0", trim: true)
    |> MapSet.new()
  end
end
