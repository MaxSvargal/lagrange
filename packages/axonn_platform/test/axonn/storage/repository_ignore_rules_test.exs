defmodule Axonn.Storage.RepositoryIgnoreRulesTest do
  @moduledoc """
  What is not source is
  not in the history, and the rule that says so is a file the builder can read.

  ## The build is simulated, and what that costs

  No compiler runs: the test writes the products one leaves --
  `_build/dev/lib/app/ebin/App.beam`, `deps/`, `assets/node_modules/`,
  `priv/static/assets/app.js` -- and then checkpoints. A checkpoint cannot tell
  a `.beam` a compiler wrote from one a test did. Not covered: a build product
  this list does not anticipate, which belongs to a workspace with a real
  application in it.

  mutant: the ignore-rule writer returns `:ok` without writing -> red on the three cases that name a rule.
  """
  use ExUnit.Case, async: true
  import Axonn.Platform.TestSupport.Helpers, only: [git: 2]

  alias Axonn.Storage.Filesystem
  alias Axonn.Storage.Repository
  alias Axonn.Studio.Workspace

  @build_products [
    "_build/dev/lib/app/ebin/Elixir.App.beam",
    "deps/phoenix/mix.exs",
    "assets/node_modules/tailwindcss/package.json",
    "priv/static/assets/app.js"
  ]

  describe "the baseline's ignore rules (design/FR-177/S7)" do
    test "🔒 a checkpoint after a build touches no path under an excluded directory" do
      root = workspace()

      for path <- @build_products do
        File.mkdir_p!(Path.dirname(Path.join(root, path)))
        File.write!(Path.join(root, path), "build output\n")
      end

      File.write!(Path.join(root, "lib/app.ex"), "defmodule App do\nend\n")

      assert {:ok, sha} = Repository.commit(root, "Checkpoint", Repository.platform_author())

      committed =
        String.split(git(root, ["show", "--name-only", "--format=", sha]), "\n", trim: true)

      assert "lib/app.ex" in committed
      assert Enum.reject(committed, &(&1 == "lib/app.ex")) == []
    end

    test "🔒 the platform's own files are excluded without being in the project's rule file" do
      root = workspace()
      File.mkdir_p!(Path.join(root, ".agent-home"))
      File.write!(Path.join(root, ".agent-home/settings.json"), "{}\n")
      File.write!(Path.join(root, "lib/app.ex"), "defmodule App do\nend\n")

      assert {:ok, sha} = Repository.commit(root, "Checkpoint", Repository.platform_author())
      refute git(root, ["show", "--name-only", "--format=", sha]) =~ ".agent-home"

      # In the platform's file, and deliberately not in the builder's.
      assert File.read!(Path.join(root, ".git/info/exclude")) =~ ".agent-home/"
      refute File.read!(Path.join(root, ".gitignore")) =~ ".agent-home"
    end

    # The application's secrets sit in the workspace as
    # plaintext, and a checkpoint that committed them would put every value
    # into the project's history, beyond the reach of removing the secret.
    test "🔒 the application's secrets and database credential are never committed" do
      root = workspace()

      for file <- [".axonn-app.env", ".axonn-db.env"],
          do: File.write!(Path.join(root, file), "SECRET='x'\n")

      refute git(root, ["status", "--porcelain", "--untracked-files=all"]) =~ ".axonn-"

      File.write!(Path.join(root, "lib/app.ex"), "defmodule App do\nend\n")

      assert {:ok, sha} = Repository.commit(root, "Checkpoint", Repository.platform_author())
      refute git(root, ["show", "--name-only", "--format=", sha]) =~ ".axonn-"
      refute File.read!(Path.join(root, ".gitignore")) =~ ".axonn-"
    end

    test "🔒 a credential an earlier checkpoint committed leaves the next one's tree" do
      root = workspace()
      File.write!(Path.join(root, ".axonn-db.env"), "AXONN_DB_PASSWORD='x'\n")
      git(root, ["add", "-f", ".axonn-db.env"])
      git(root, ["commit", "-q", "-m", "Checkpoint"])

      {:ok, ^root} = Repository.ensure(root)
      File.write!(Path.join(root, "lib/app.ex"), "defmodule App do\nend\n")

      assert {:ok, sha} = Repository.commit(root, "Checkpoint", Repository.platform_author())
      refute git(root, ["ls-tree", "-r", "--name-only", sha]) =~ ".axonn-db.env"
      assert File.exists?(Path.join(root, ".axonn-db.env"))
    end

    test "🔒 the rule file is one the code view shows and the reader can open" do
      root = workspace()

      assert {:ok, entries} = Workspace.entries(root, ".")
      assert Enum.any?(entries, &(&1.name == ".gitignore" and &1.kind == :file))

      assert {:ok, contents} = Workspace.source(root, ".gitignore")
      assert contents =~ "/_build/"

      # And it is in the history, because it is the project's file: a builder
      # who changes it changes their own repository.
      assert git(root, ["log", "--name-only", "--format=", "--", ".gitignore"]) =~ ".gitignore"
    end

    test "a workspace that came with its own rule file keeps it" do
      root =
        Path.join(Filesystem.root(), "ignore-rules-test/w-#{System.unique_integer([:positive])}")

      File.mkdir_p!(root)
      on_exit(fn -> File.rm_rf!(root) end)
      File.write!(Path.join(root, ".gitignore"), "/my_own/\n")

      assert {:ok, ^root} = Repository.ensure(root)
      assert File.read!(Path.join(root, ".gitignore")) == "/my_own/\n"
    end
  end

  defp workspace do
    root =
      Path.join(Filesystem.root(), "ignore-rules-test/w-#{System.unique_integer([:positive])}")

    File.mkdir_p!(Path.join(root, "lib"))
    on_exit(fn -> File.rm_rf!(root) end)
    {:ok, ^root} = Repository.ensure(root)
    root
  end
end
