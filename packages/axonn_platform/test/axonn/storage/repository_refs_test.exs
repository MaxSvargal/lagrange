defmodule Axonn.Storage.RepositoryRefsTest do
  @moduledoc """
  The artifact
  is a commit, moving it between two workspaces under one tenant root is a
  local object transfer, and the count of what is about to move is
  `git rev-list --count`.

  ## Two workspaces on disk, and no mechanism for either

  `Axonn.Storage.Filesystem.workspace_path/1` joins tenant, `"workspaces"` and
  the environment_ref, so a development and a staging workspace are two sibling
  directories with no shared history. Every case builds both and runs git in
  them: whether an object arrives in a repository that never heard of it is
  something a stubbed git cannot answer.

  ## ⚠️ Never-published, zero and unknown are three answers

  `studio/FR-060/S2`. `{:ok, 0}` says *nothing changed since you published*;
  `{:ok, :unknown}` says *your pin names a commit this workspace cannot see*.

  ## Fault injection

  - mutant: `count_since/2` answers `{:ok, 0}` for an unknown sha -> red on *a pin this workspace cannot see is unknown, and not zero*.
  - mutant: `checkout_slot/3` cleans with `-fdxq` -> red on *moves a slot, keeps its ignored build, and drops its strays*.
  """
  use ExUnit.Case, async: true

  alias Axonn.Storage.Filesystem
  alias Axonn.Storage.Repository
  alias Axonn.Platform.TestKit.GitTemplate
  alias Axonn.Storage.Workspace.Session

  @published_ref "refs/heads/axonn-published"

  setup_all do
    %{template: GitTemplate.ensured!("repository-refs")}
  end

  describe "fetch_commit/3" do
    @tag subject: "Axonn.Storage.Repository/moves-one-commit-workspace-never"
    test "moves one commit into a workspace that has never seen it", %{template: template} do
      source = workspace(template)
      target = workspace(template)
      sha = commit(source, "lib/app/report.ex", "# the artifact\n")

      refute holds?(target, sha), "the target already had the commit"

      assert {:ok, ^sha} = Repository.fetch_commit(target, source, sha)
      assert holds?(target, sha)
    end

    @tag subject: "Axonn.Storage.Repository/moves-nothing-objects"
    test "moves nothing but the objects", %{template: template} do
      source = workspace(template)
      target = workspace(template)
      before = git(target, ["rev-parse", "HEAD"])
      sha = commit(source, "lib/app/report.ex", "# the artifact\n")

      assert {:ok, ^sha} = Repository.fetch_commit(target, source, sha)

      assert git(target, ["rev-parse", "HEAD"]) == before, "the fetch moved HEAD"
      assert git(target, ["status", "--porcelain"]) == ""
      refute File.exists?(Path.join(target, "lib/app/report.ex")), "the fetch wrote the tree"
    end

    @tag subject: "Axonn.Storage.Repository/sha-source-hold-named-passed"
    test "a sha the source does not hold is named, not passed on as a git failure", %{
      template: template
    } do
      source = workspace(template)
      target = workspace(template)
      elsewhere = commit(workspace(template), "lib/app/other.ex", "# a third workspace\n")

      assert {:error, {:commit_not_found, ^elsewhere}} =
               Repository.fetch_commit(target, source, elsewhere)
    end

    @tag subject: "Axonn.Storage.Repository/refuses-argument-commit-id-before"
    test "refuses an argument that is not a commit id before it reaches git", %{
      template: template
    } do
      source = workspace(template)
      target = workspace(template)

      assert {:error, {:not_a_commit_id, "--upload-pack=touch /tmp/pwned"}} =
               Repository.fetch_commit(target, source, "--upload-pack=touch /tmp/pwned")
    end
  end

  describe "Repository.publish_ref/3" do
    @tag subject: "Axonn.Storage.Repository/checks-artifact-workspace-tree-artifact"
    test "checks the artifact out, so the workspace's tree is the artifact's tree", %{
      template: template
    } do
      source = workspace(template)
      target = workspace(template)
      sha = commit(source, "lib/app/report.ex", "# the artifact\n")
      {:ok, ^sha} = Repository.fetch_commit(target, source, sha)

      assert {:ok, ^sha} = Repository.publish_ref(target, @published_ref, sha)

      assert File.read!(Path.join(target, "lib/app/report.ex")) == "# the artifact\n"
      assert git(target, ["rev-parse", "HEAD"]) == sha
      assert git(target, ["rev-parse", @published_ref]) == sha
      assert git(target, ["symbolic-ref", "HEAD"]) == @published_ref
      assert git(target, ["status", "--porcelain"]) == ""
    end

    @tag subject: "Axonn.Storage.Repository/second-replaces-first-artifact-tree"
    test "a second ref replaces the first artifact's tree", %{template: template} do
      source = workspace(template)
      target = workspace(template)
      first = commit(source, "lib/app/gone.ex", "# the first artifact\n")
      File.rm!(Path.join(source, "lib/app/gone.ex"))
      second = commit(source, "lib/app/report.ex", "# the second artifact\n")

      {:ok, ^first} = Repository.fetch_commit(target, source, first)
      {:ok, ^first} = Repository.publish_ref(target, @published_ref, first)
      {:ok, ^second} = Repository.fetch_commit(target, source, second)

      assert {:ok, ^second} = Repository.publish_ref(target, @published_ref, second)

      assert File.read!(Path.join(target, "lib/app/report.ex")) == "# the second artifact\n"
      refute File.exists?(Path.join(target, "lib/app/gone.ex")), "the first artifact lingered"
    end

    @tag subject: "Axonn.Storage.Repository/refuses-commit-workspace-hold-rather"
    test "refuses a commit this workspace does not hold rather than checking out something else",
         %{template: template} do
      source = workspace(template)
      target = workspace(template)
      sha = commit(source, "lib/app/report.ex", "# never fetched\n")

      assert {:error, {:commit_not_found, ^sha}} =
               Repository.publish_ref(target, @published_ref, sha)
    end

    @tag subject: "Axonn.Storage.Repository/refuses-ref-name-branch"
    test "refuses a ref that does not name a branch", %{template: template} do
      source = workspace(template)
      target = workspace(template)
      sha = commit(source, "lib/app/report.ex", "# the artifact\n")
      {:ok, ^sha} = Repository.fetch_commit(target, source, sha)

      assert {:error, {:not_a_branch_ref, "refs/axonn/published"}} =
               Repository.publish_ref(target, "refs/axonn/published", sha)
    end
  end

  describe "checkout_slot/3" do
    @tag subject: "Axonn.Storage.Repository/makes-slot-holds-commit-leaves"
    test "makes a slot that holds the commit, and leaves the root's status clean", %{
      template: template
    } do
      root = workspace(template)
      sha = commit(root, "lib/app/report.ex", "# first\n")

      assert {:ok, ^sha} = Repository.checkout_slot(root, "a", sha)
      assert File.read!(Path.join(root, ".slots/a/lib/app/report.ex")) == "# first\n"
      assert git(Path.join(root, ".slots/a"), ["rev-parse", "HEAD"]) == sha
      assert git(root, ["status", "--porcelain"]) == ""
    end

    @tag subject: "Axonn.Storage.Repository/moves-slot-keeps-ignored-build"
    test "moves a slot, keeps its ignored build, and drops its strays", %{template: template} do
      root = workspace(template)
      commit(root, ".gitignore", "/_build/\n")
      first = commit(root, "lib/app/report.ex", "# first\n")
      {:ok, _} = Repository.checkout_slot(root, "b", first)
      slot = Path.join(root, ".slots/b")
      File.mkdir_p!(Path.join(slot, "_build"))
      File.write!(Path.join(slot, "_build/compiled"), "beam")
      File.write!(Path.join(slot, "stray.ex"), "# left by a crash\n")
      File.write!(Path.join(slot, "lib/app/report.ex"), "# edited in place\n")

      second = commit(root, "lib/app/report.ex", "# second\n")

      assert {:ok, ^second} = Repository.checkout_slot(root, "b", second)
      assert File.read!(Path.join(slot, "lib/app/report.ex")) == "# second\n"
      assert File.read!(Path.join(slot, "_build/compiled")) == "beam"
      refute File.exists?(Path.join(slot, "stray.ex"))
    end

    @tag subject: "Axonn.Storage.Repository/moving-one-slot-leaves-other"
    test "moving one slot leaves the other where it was", %{template: template} do
      root = workspace(template)
      first = commit(root, "lib/app/report.ex", "# first\n")
      {:ok, _} = Repository.checkout_slot(root, "a", first)
      second = commit(root, "lib/app/report.ex", "# second\n")

      assert {:ok, ^second} = Repository.checkout_slot(root, "b", second)
      assert File.read!(Path.join(root, ".slots/a/lib/app/report.ex")) == "# first\n"
    end

    @tag subject: "Axonn.Storage.Repository/names-two-slots"
    test "names only the two slots", %{template: template} do
      root = workspace(template)
      sha = commit(root, "lib/app/report.ex", "# first\n")

      assert {:error, {:not_a_slot, "../x"}} = Repository.checkout_slot(root, "../x", sha)
      refute File.exists?(Path.join(root, ".slots"))
    end
  end

  describe "count_since/2" do
    @tag subject: "Axonn.Storage.Repository/counts-commits-head-ahead-published"
    test "counts the commits HEAD is ahead of the published one", %{template: template} do
      root = workspace(template)
      published = commit(root, "lib/app/report.ex", "# one\n")
      commit(root, "lib/app/report.ex", "# two\n")
      commit(root, "lib/app/other.ex", "# three\n")

      assert {:ok, 2} = Repository.count_since(root, published)
    end

    @tag subject: "Axonn.Storage.Repository/workspace-sitting-published-commit-zero"
    test "a workspace sitting on the published commit is zero", %{template: template} do
      root = workspace(template)
      published = commit(root, "lib/app/report.ex", "# one\n")

      assert {:ok, 0} = Repository.count_since(root, published)
    end

    @tag subject: "Axonn.Storage.Repository/pin-never-published-count"
    test "no pin is never published, and not a count", %{template: template} do
      root = workspace(template)
      commit(root, "lib/app/report.ex", "# one\n")

      assert {:ok, :never_published} = Repository.count_since(root, nil)
    end

    @tag subject: "Axonn.Storage.Repository/pin-workspace-see-unknown-zero"
    test "a pin this workspace cannot see is unknown, and not zero", %{template: template} do
      root = workspace(template)
      commit(root, "lib/app/report.ex", "# one\n")
      elsewhere = commit(workspace(template), "lib/app/other.ex", "# another workspace\n")

      assert {:ok, :unknown} = Repository.count_since(root, elsewhere)
    end
  end

  describe "through the session" do
    @tag subject: "Axonn.Storage.Repository/writes-go-through-one-process"
    test "the ref writes go through the one process that may make them", %{template: template} do
      source = workspace(template)
      target = workspace(template)
      sha = commit(source, "lib/app/report.ex", "# the artifact\n")

      assert {:ok, ^sha} = Session.fetch_commit(target, source, sha)
      assert {:ok, ^sha} = Session.publish_ref(target, @published_ref, sha)

      assert File.read!(Path.join(target, "lib/app/report.ex")) == "# the artifact\n"
    end
  end

  defp author, do: Repository.platform_author()

  # Two sibling directories under one tenant root, which is what
  # `Filesystem.workspace_path/1` produces for two environment_ref values of one project.
  defp workspace(template) do
    root =
      Path.join(
        Filesystem.root(),
        "repository-refs-test/w-#{System.unique_integer([:positive])}"
      )

    GitTemplate.copy!(template, root)
    on_exit(fn -> File.rm_rf!(root) end)
    {:ok, ^root} = Repository.ensure(root)
    root
  end

  defp commit(root, path, contents) do
    absolute = Path.join(root, path)
    File.mkdir_p!(Path.dirname(absolute))
    File.write!(absolute, contents)
    {:ok, sha} = Repository.commit(root, "Write #{path}", author())
    sha
  end

  defp holds?(root, sha) do
    git(root, ["rev-parse", "--verify", "--quiet", sha <> "^{commit}"]) == sha
  end

  defp git(root, args) do
    {output, _status} =
      System.cmd("git", args,
        cd: root,
        env: [
          {"GIT_CONFIG_GLOBAL", "/dev/null"},
          {"GIT_CONFIG_SYSTEM", "/dev/null"},
          {"GIT_CONFIG_NOSYSTEM", "1"}
        ],
        stderr_to_stdout: true
      )

    String.trim(output)
  end
end
