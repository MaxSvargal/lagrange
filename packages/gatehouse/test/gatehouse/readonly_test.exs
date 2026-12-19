defmodule Gatehouse.ReadonlyTest do
  @moduledoc "An agent does not edit the `readonly:` paths (`verification/FR-1003`)."
  # guards: Gatehouse.Readonly
  use ExUnit.Case, async: true

  import Gatehouse.GitFixture

  alias Gatehouse.{Readonly, Steps}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @tag scenario: "verification/FR-1003/S1"
  test "an agent's diff that changes .gatehouse.exs blocks and names the path and glob",
       %{tmp_dir: dir} do
    repo!(dir, %{".gatehouse.exs" => ~s([readonly: [".gatehouse.exs"]]\n)})
    git!(dir, ["checkout", "-q", "-b", "work"])
    put!(dir, ".gatehouse.exs", ~s([readonly: []]\n))

    assert {:error, text} = Readonly.run(dir, actor: :agent)

    assert text =~
             ~s(.gatehouse.exs: modified against main, and `readonly:` holds ".gatehouse.exs")
  end

  test "a person's diff to the same path is reported", %{tmp_dir: dir} do
    repo!(dir, %{".gatehouse.exs" => ~s([readonly: [".gatehouse.exs"]]\n)})
    git!(dir, ["checkout", "-q", "-b", "work"])
    put!(dir, ".gatehouse.exs", ~s([readonly: []]\n))

    assert {:warned, text} = Readonly.run(dir, actor: :person)
    assert text =~ ".gatehouse.exs: modified against main"
  end

  test "an added or deleted read-only file counts", %{tmp_dir: dir} do
    repo!(dir, %{
      ".gatehouse.exs" => ~s([readonly: ["contracts/**"]]\n),
      "contracts/a.yaml" => "a\n"
    })

    git!(dir, ["checkout", "-q", "-b", "work"])
    File.rm!(Path.join(dir, "contracts/a.yaml"))
    put!(dir, "contracts/b.yaml", "b\n")

    assert {:error, text} = Readonly.run(dir, actor: :agent)
    assert text =~ "contracts/a.yaml: deleted against main"
    assert text =~ "contracts/b.yaml: added against main"
  end

  @tag scenario: "verification/FR-1003/S2"
  test "with no `readonly:` and no install the step finds nothing", %{tmp_dir: dir} do
    assert Readonly.run(dir, actor: :agent) == :ok

    repo!(dir, %{".gatehouse.exs" => "[]\n"})
    git!(dir, ["checkout", "-q", "-b", "work"])
    put!(dir, ".gatehouse.exs", "[tests: []]\n")

    assert Readonly.run(dir, actor: :agent) == :ok
  end

  describe "a configured base branch" do
    # `develop` is behind `main`, which holds the read-only file differently;
    # the work branch is cut from `develop`.
    setup %{tmp_dir: dir} do
      repo!(dir, %{
        ".gatehouse.exs" => ~s([base: "develop", readonly: ["config/*.exs"]]\n),
        "config/runtime.exs" => "import Config\n"
      })

      git!(dir, ["branch", "develop"])
      put!(dir, "config/runtime.exs", "import Config\nconfig :app, main: true\n")
      commit!(dir, "main moves on")
      git!(dir, ["checkout", "-q", "-b", "work", "develop"])
      put!(dir, "config/runtime.exs", "import Config\nconfig :app, work: true\n")
      :ok
    end

    @tag scenario: "verification/FR-1003/S3"
    test "the step compares against develop, blocks, and names it", %{tmp_dir: dir} do
      assert {:error, text} = Readonly.run(dir, actor: :agent)
      assert text =~ "config/runtime.exs: modified against develop"
      refute text =~ "main"
    end

    test "a base the caller names wins over the setting", %{tmp_dir: dir} do
      assert {:error, text} = Readonly.run(dir, actor: :agent, base: "main")
      assert text =~ "config/runtime.exs: modified against main"
    end
  end

  test "the built-in step reads the project's root" do
    assert %{name: "readonly", guards: :security} = Steps.step(:readonly)
  end

  @tag scenario: "coding-loop/FR-10399/S1"
  test "a checkout git cannot read fails the step, it never passes", %{tmp_dir: dir} do
    repo!(dir, %{".gatehouse.exs" => ~s([readonly: ["specs/**"]]\n), "specs/a.md" => "a\n"})
    git!(dir, ["checkout", "-q", "-b", "work"])
    put!(dir, "specs/a.md", "edited\n")
    File.rename!(Path.join(dir, ".git"), Path.join(dir, "git.moved"))
    File.write!(Path.join(dir, ".git"), "gitdir: #{Path.join(dir, "gone")}\n")

    assert {:error, text} = Readonly.run(dir, actor: :agent)
    assert text =~ "cannot read the git checkout"
  end
end
