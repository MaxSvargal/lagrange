defmodule Lagrange.Storage.RepositoryEnsureTest do
  @moduledoc """
  `Repository.ensure/1` is idempotent, and
  after it a directory is a repository holding exactly one commit whose tree is
  what the directory holds.

  ## Why a property and not five examples

  The interesting inputs are shapes: an empty directory, one file, a nested
  path, a path with a space, a directory already a repository. The generator
  produces them and their combinations, and two assertions grade every draw.

  ## ⚠️ What "the tree equals the directory" is checked against

  `git status --porcelain` alone passes for a commit of *nothing* under a
  covering `.gitignore`, so the assertion is set equality between `git ls-files`
  and the paths the generator wrote; the status check is the second half.

  ## Fault injection

  - mutant: `ensure/1` always calls `initialize/1` -> red on "running it twice moved HEAD".
  - mutant: the baseline commit drops `--allow-empty` -> red on the empty-directory draw.
  - mutant: `repository?/1` reads `--show-prefix` as yes/no -> red on "a directory inside another repository gets its own".
  - mutant: `repository?/1` reads `--git-dir` as `.git` -> red on "a linked worktree's top is left as it is".
  - mutant: `repository?/1` compares `--show-toplevel` with the root -> green; only a symlinked root separates them.
  """
  use ExUnit.Case, async: true
  # guards: sandbox requirement: a workspace is a history from the moment it exists
  use ExUnitProperties

  # The default 60s budget is not enough: one draw runs eight to ten `git`
  # subprocesses and `max_runs: 25` puts 200 to 250 under one test's clock,
  # which crosses 60s inside a loaded `mix prepush`. Cutting `max_runs` would
  # grade less, so the clock moves instead.
  @moduletag timeout: 300_000

  alias Lagrange.Storage.Filesystem
  alias Lagrange.Storage.Repository

  describe "ensure/1 over generated directory contents" do
    @tag subject: "Lagrange.Storage.Repository/idempotent-leaves-one-commit-tree"
    property "is idempotent, and leaves one commit whose tree is the directory" do
      check all(
              files <- files(),
              already_a_repository? <- boolean(),
              max_runs: 25
            ) do
        root = fresh()
        Enum.each(files, &write(root, &1))
        if already_a_repository?, do: seed_repository(root)

        assert {:ok, ^root} = Repository.ensure(root)
        assert {:ok, head} = Repository.head(root)

        assert {:ok, ^root} = Repository.ensure(root),
               "a second ensure/1 refused a directory the first one made a repository"

        assert {:ok, ^head} = Repository.head(root), "running it twice moved HEAD"

        assert commit_count(root) == 1,
               "expected one commit reachable from HEAD, got #{commit_count(root)}"

        # `ensure/1` writes the project's `.gitignore` into a workspace it
        # makes a repository, and commits it with the baseline. A directory that
        # was already a repository keeps whatever its author decided.
        drawn = MapSet.new(files, fn {path, _contents} -> path end)
        expected = if already_a_repository?, do: drawn, else: MapSet.put(drawn, ".gitignore")

        assert tracked(root) == expected
        assert git(root, ["status", "--porcelain"]) == ""
      end
    end
  end

  describe "ensure/1 in a directory that is not its own repository" do
    @tag subject: "Lagrange.Storage.Repository/workspace-inside-another-repository-gets"
    test "a workspace inside another repository gets its own" do
      outer = fresh()
      seed_repository(outer)
      root = Path.join(outer, "workspaces/env-1")
      File.mkdir_p!(root)
      File.write!(Path.join(root, "mix.exs"), "# generated")

      assert {:ok, ^root} = Repository.ensure(root)

      assert git(root, ["rev-parse", "--git-dir"]) |> String.trim() == ".git",
             "the workspace answered with the enclosing repository's git dir"

      assert tracked(root) == MapSet.new(["mix.exs", ".gitignore"])

      refute git(outer, ["status", "--porcelain"]) =~ "workspaces/env-1/mix.exs",
             "the outer repository can see into the workspace's own history"
    end
  end

  describe "ensure/1 at a linked worktree's top" do
    @tag subject: "Lagrange.Storage.Repository/linked-worktree-top-left-as-is"
    test "a linked worktree's top is left as it is" do
      main = fresh()
      seed_repository(main)

      root =
        Path.join(Filesystem.root(), "repository-test/wt-#{System.unique_integer([:positive])}")

      on_exit(fn -> File.rm_rf!(root) end)
      git(main, ["worktree", "add", "--quiet", "-b", "side", root])
      head = git(root, ["rev-parse", "HEAD"])

      Repository.ensure(root)

      assert git(root, ["rev-parse", "HEAD"]) == head,
             "ensure/1 committed a baseline onto the worktree's branch"
    end
  end

  describe "commit/3" do
    @tag subject: "Lagrange.Storage.Repository/refuses-working-tree-nothing-commit"
    test "refuses a working tree with nothing in it to commit" do
      root = fresh()
      File.write!(Path.join(root, "mix.exs"), "# generated")
      {:ok, ^root} = Repository.ensure(root)

      assert {:error, :nothing_to_commit} =
               Repository.commit(root, "Save nothing", Repository.platform_author())
    end
  end

  defp files do
    uniq_list_of(
      tuple({relative_path(), binary(min_length: 0, max_length: 32)}),
      max_length: 4,
      uniq_fun: fn {path, _contents} -> path end
    )
  end

  # "a path with a space" is in the task's oracle by name, so it is a member of
  # the segment alphabet rather than something a generic string generator might
  # eventually produce.
  defp relative_path do
    bind(list_of(directory_segment(), max_length: 2), fn directories ->
      map(file_segment(), &Path.join(directories ++ [&1]))
    end)
  end

  # ⚠️ Two alphabets with nothing in common, so no draw asks for a path that is
  # a directory in one file and a file in another -- "lib" and "lib/x" together
  # is a contradiction about the filesystem, not a case worth grading.
  defp directory_segment, do: member_of(["lib", "a b", "sub", "Ünïcode"])

  defp file_segment,
    do: member_of(["mod.ex", "a file.txt", "README", "dot.name.json", "Ünïcode.md"])

  # ⚠️ Not `tmp_dir`: `Repository` refuses to run git outside
  # `Lagrange.Storage.Filesystem.root/0`, so a test elsewhere would test the refusal.
  # The directory is uniquely named per draw, so this stays `async: true`.
  defp fresh do
    root =
      Path.join(Filesystem.root(), "repository-test/w-#{System.unique_integer([:positive])}")

    File.mkdir_p!(root)
    on_exit(fn -> File.rm_rf!(root) end)
    root
  end

  defp write(root, {path, contents}) do
    absolute = Path.join(root, path)
    File.mkdir_p!(Path.dirname(absolute))
    File.write!(absolute, contents)
  end

  # A directory that is already a repository, with a commit of its own, so the
  # draw grades "does nothing when it already is one" rather than "does not
  # crash on a `.git`".
  defp seed_repository(root) do
    git(root, ["init", "--initial-branch", "main"])
    git(root, ["add", "--all", "."])

    git(root, [
      "-c",
      "user.name=Someone Else",
      "-c",
      "user.email=someone@example.test",
      "commit",
      "--allow-empty",
      "--message",
      "seeded"
    ])

    :ok
  end

  defp commit_count(root) do
    root |> git(["rev-list", "--count", "HEAD"]) |> String.trim() |> String.to_integer()
  end

  # `-z` rather than a line split: without it git quotes and octal-escapes any
  # path outside ASCII (`core.quotePath` is on by default), so the unicode draw
  # compares an escaped string against a real filename and fails over git's
  # display convention rather than over anything this module did.
  defp tracked(root) do
    root
    |> git(["ls-files", "-z"])
    |> String.split("\0", trim: true)
    |> MapSet.new()
  end

  # The test asks git its own questions rather than going back through
  # `Repository`, so a bug in the module cannot answer for itself. The config
  # pinning is here for the same reason it is in the module: this suite must
  # read the same on a host whose `~/.gitconfig` sets `core.hooksPath`.
  defp git(root, args) do
    {output, 0} =
      System.cmd("git", args,
        cd: root,
        env: [
          {"GIT_CONFIG_GLOBAL", "/dev/null"},
          {"GIT_CONFIG_SYSTEM", "/dev/null"},
          {"GIT_CONFIG_NOSYSTEM", "1"}
        ],
        stderr_to_stdout: true
      )

    output
  end
end
