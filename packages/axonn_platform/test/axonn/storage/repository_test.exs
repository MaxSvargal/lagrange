defmodule Axonn.Storage.RepositoryTest do
  @moduledoc """
  git availability as a deployment fact, and a refusal an operator can run.

  ## ⚠️ `async: false`: `PATH` is per-VM, not per-process

  Emptying it under `async: true` empties it for every test beside it.

  The emptying is restored in the same test, and again in `on_exit` in case the
  assertion between them raises.

  ## Fault injection

  - mutant: `remedy/0` resolves package managers via `System.find_executable/1` and lets macOS fall through -> red on *the remedy is a command to run*.
  - mutant: `@confining_env` drops `GIT_CONFIG_GLOBAL` -> red: the host's `core.hooksPath` kills the baseline commit.
  - mutant: `directory/1` drops the `Confinement.check_all/2` clause -> red on *refuses a directory that is not under it*.

  The remedy is graded against `generic_remedy/0`, not by resolving its first
  word: the generic pointer reads *"install git from ..."*, and
  `/usr/bin/install` exists on most hosts.
  """
  # Sync: the OS env vars are one per node.
  use ExUnit.Case, async: false
  # guards: sandbox requirement: a workspace is a history from the moment it exists

  alias Axonn.Storage.Filesystem
  alias Axonn.Storage.Author
  alias Axonn.Storage.Repository

  describe "available?/0" do
    @tag subject: "Axonn.Storage.Repository/answers-yes-host-git-host"
    test "answers yes on a host that has git, which this host does" do
      assert Repository.available?()
    end

    @tag subject: "Axonn.Storage.Repository/answers-git-resolved"
    test "answers no when git cannot be resolved" do
      refute without_path(fn -> Repository.available?() end)
    end
  end

  describe "check_available/0" do
    @tag subject: "Axonn.Storage.Repository/passes-git-runnable"
    test "passes when git is runnable here" do
      assert :ok = Repository.check_available()
    end

    @tag subject: "Axonn.Storage.Repository/refuses-remedy-git-resolved"
    test "refuses with a remedy when git cannot be resolved" do
      assert {:error, {:git_unavailable, remedy}} =
               without_path(fn -> Repository.check_available() end)

      assert is_binary(remedy)
      assert remedy != ""
    end

    @tag subject: "Axonn.Storage.Repository/remedy-command-run-sentence-about"
    test "the remedy is a command to run, not a sentence about git" do
      {:error, {:git_unavailable, remedy}} =
        without_path(fn -> Repository.check_available() end)

      # A command starts with the program to run. `git` itself is what is
      # missing, so a remedy naming it as the executable would be circular.
      [program | arguments] = String.split(remedy, " ", trim: true)

      refute program == "git"
      assert arguments != [], "#{inspect(remedy)} names a program with nothing to do"

      # The remedy has to be actionable on THIS host, which is the whole point
      # of `sandbox`'s *a refusal names a remedy that exists on this host*.
      #
      # ⚠️ No `or "it pointed at git-scm.com"` escape: the degraded remedy IS the
      # generic pointer, so that clause would pass the moduledoc's mutant.
      #
      # The generic branch stays in `remedy/0` for a host nothing identifies;
      # this host is one it identifies.
      assert remedy != Repository.generic_remedy(),
             "this host is one `remedy/0` can identify, and it fell through anyway"

      assert System.find_executable(program) != nil,
             "#{inspect(remedy)} names #{program}, which is not on this host"
    end
  end

  describe "outside the configured storage root" do
    @tag subject: "Axonn.Storage.Repository/refuses-directory-under-create-one"
    test "refuses a directory that is not under it, and does not create one there" do
      outside =
        Path.join(System.tmp_dir!(), "axonn-outside-#{System.unique_integer([:positive])}")

      File.mkdir_p!(outside)
      on_exit(fn -> File.rm_rf!(outside) end)

      assert {:error, _refusal} = Repository.ensure(outside)

      refute File.exists?(Path.join(outside, ".git")),
             "git ran in a directory `Confinement` had not passed"
    end
  end

  describe "with a hostile global git configuration on the host" do
    setup :hostile_global_config

    @tag subject: "Axonn.Storage.Repository/initializes-platform-branch-host"
    test "initializes on the platform's branch, not the host's", %{root: root} do
      assert {:ok, ^root} = Repository.ensure(root)

      assert branch(root) == "main",
             "init.defaultBranch from the host's config reached the workspace"
    end

    @tag subject: "Axonn.Storage.Repository/commits-without-running-host-hooks"
    test "commits without running the host's hooks or its identity", %{
      root: root,
      marker: marker
    } do
      {:ok, ^root} = Repository.ensure(root)
      File.write!(Path.join(root, "report.html"), "<p>edited</p>")

      author = Author.person("Report Writer", "writer@example.com")

      assert {:ok, sha} = Repository.commit(root, "Save report.html", author)

      refute File.exists?(marker),
             "core.hooksPath from the host's config ran a hook inside the workspace"

      assert log(root, "%an <%ae>", sha) ==
               "Report Writer <writer@example.com>"

      refute root |> Path.join(".git/config") |> File.read!() =~ "writer@example.com",
             "identity was written into the repository's config instead of passed per invocation"
    end
  end

  # The confinement oracle: a `~/.gitconfig` that would change what git does,
  # pointed at through `GIT_CONFIG_GLOBAL` because that is the name a real one
  # is read under. `core.hooksPath` makes every commit run a hook that fails,
  # `merge.ours.driver` names a driver that does not exist, and the identity,
  # signing and default-branch settings are the quiet ones a host would
  # otherwise donate to a workspace.
  defp hostile_global_config(_context) do
    base = Path.join(Filesystem.root(), "hostile-#{System.unique_integer([:positive])}")
    hooks = Path.join(base, "hooks")
    marker = Path.join(base, "the-hook-ran")
    root = Path.join(base, "workspace")
    File.mkdir_p!(hooks)
    File.mkdir_p!(root)

    File.write!(Path.join(hooks, "pre-commit"), """
    #!/bin/sh
    echo ran > #{marker}
    exit 1
    """)

    File.chmod!(Path.join(hooks, "pre-commit"), 0o755)

    config = Path.join(base, "gitconfig")

    File.write!(config, """
    [core]
    	hooksPath = #{hooks}
    [user]
    	name = Hostile Host
    	email = hostile@example.invalid
    [commit]
    	gpgsign = true
    [init]
    	defaultBranch = hostile-branch
    [merge "ours"]
    	driver = false
    """)

    original = System.get_env("GIT_CONFIG_GLOBAL")
    System.put_env("GIT_CONFIG_GLOBAL", config)

    on_exit(fn ->
      if original, do: System.put_env("GIT_CONFIG_GLOBAL", original)
      if !original, do: System.delete_env("GIT_CONFIG_GLOBAL")
      File.rm_rf!(base)
    end)

    %{root: root, marker: marker}
  end

  defp branch(root), do: git(root, ["rev-parse", "--abbrev-ref", "HEAD"])

  defp log(root, format, sha), do: git(root, ["log", "-1", "--format=" <> format, sha])

  # Asks git directly rather than through `Repository`, and pins the config off
  # for itself so the hostile file this module installs cannot answer for git.
  defp git(root, args) do
    {output, 0} =
      System.cmd("git", args,
        cd: root,
        env: [{"GIT_CONFIG_GLOBAL", "/dev/null"}, {"GIT_CONFIG_NOSYSTEM", "1"}],
        stderr_to_stdout: true
      )

    String.trim(output)
  end

  defp without_path(fun) do
    original = System.get_env("PATH")
    on_exit(fn -> restore_path(original) end)

    System.put_env("PATH", "")

    try do
      fun.()
    after
      restore_path(original)
    end
  end

  defp restore_path(nil), do: System.delete_env("PATH")
  defp restore_path(original), do: System.put_env("PATH", original)
end
