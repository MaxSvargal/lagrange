defmodule Mix.Tasks.Lagrange.UpgradeRestoreTest do
  @moduledoc "A failed pin bump puts the product's tree back (`platform/FR-349`)."
  use ExUnit.Case, async: true
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @cleared ~w(MIX_ENV MIX_DEPS_PATH MIX_BUILD_PATH MIX_BUILD_ROOT MIX_LOCKFILE MIX_TARGET LAGRANGE_PATH)

  @upgrader """
  defmodule Mix.Tasks.LagrangeFixture.Upgrade do
    use Mix.Task

    def run([_from, _to | _rest]) do
      File.write!("site.yml", "rewritten\\n")
      if File.exists?("add_file"), do: File.write!("lib/new.ex", "defmodule New do\\nend\\n")
      if File.exists?("fail_upgrade"), do: Mix.raise("upgrade failed")
    end
  end
  """

  setup %{tmp_dir: tmp} do
    LagrangeTestKit.Env.with_env(Map.new(@cleared, &{&1, nil}))

    framework = Path.join(tmp, "framework")
    package = Path.join(framework, "packages/lagrange_fixture")

    write(package, %{
      "mix.exs" =>
        ~s|defmodule LagrangeFixture.MixProject do\n  use Mix.Project\n  def project, do: [app: :lagrange_fixture, version: "0.1.0"]\nend\n|,
      "CHANGELOG.md" => "# Changelog\n\n## Unreleased\n",
      "api.snapshot" => "module LagrangeFixture.Old\n",
      "lib/lagrange_fixture/old.ex" => "defmodule LagrangeFixture.Old do\nend\n"
    })

    old = record(framework, "Add the fixture package")

    write(package, %{
      "lib/mix/tasks/lagrange_fixture.upgrade.ex" => @upgrader,
      "CHANGELOG.md" => "# Changelog\n\n## Unreleased\n\n- Rewrites site.yml.\n"
    })

    new = record(framework, "Add the fixture upgrader")
    product = Path.join(tmp, "product")

    write(product, %{
      "mix.exs" => """
      defmodule Product.MixProject do
        use Mix.Project

        def project,
          do: [app: :product, version: "0.1.0", deps: deps(), aliases: [precommit: ["cmd test ! -e fail_precommit"]]]

        defp deps do
          [
            {:lagrange, git: #{inspect(framework)}, ref: "#{old}", manager: :make, app: false, compile: false},
            {:lagrange_fixture, path: "deps/lagrange/packages/lagrange_fixture"}
          ]
        end
      end
      """,
      "lib/product.ex" => "defmodule Product do\nend\n",
      "site.yml" => "generated\n",
      ".gitignore" => "/deps/\n/_build/\n/tmp/\n"
    })

    {_out, 0} =
      System.cmd("mix", ["deps.get"],
        cd: product,
        env: Gatehouse.Tests.ChildEnv.env(Enum.map(@cleared, &{&1, nil})),
        stderr_to_stdout: true
      )

    record(product, "The product")
    File.write!(Path.join(product, "own.txt"), "mine\n")

    %{product: product, old: old, new: new}
  end

  defp upgrade(product, args),
    do: Mix.Tasks.Lagrange.Upgrade.run(args, root: product, shell: Mix.Shell.Process)

  defp write(dir, files) do
    for {path, contents} <- files do
      File.mkdir_p!(Path.dirname(Path.join(dir, path)))
      File.write!(Path.join(dir, path), contents)
    end
  end

  defp git(repo, args) do
    {out, 0} =
      System.cmd("git", ["-c", "user.name=t", "-c", "user.email=t@t" | args],
        cd: repo,
        stderr_to_stdout: true
      )

    String.trim(out)
  end

  defp record(repo, subject) do
    if !File.dir?(Path.join(repo, ".git")), do: git(repo, ["init", "-b", "main", "--quiet"])
    git(repo, ["add", "-A"])
    git(repo, ["commit", "--quiet", "-m", subject])
    git(repo, ["rev-parse", "HEAD"])
  end

  defp output do
    receive do
      {:mix_shell, _kind, [text]} -> text <> output()
    after
      0 -> ""
    end
  end

  defp refs(product), do: git(product, ["for-each-ref", "refs/lagrange/upgrade/"])

  @tag scenario: "platform/FR-349/S1"
  test "a red precommit after the rewrites leaves the tree as it was", %{
    product: product,
    new: new
  } do
    File.write!(Path.join(product, "fail_precommit"), "")
    status = git(product, ["status", "--porcelain"])

    assert catch_exit(upgrade(product, [new])) == {:shutdown, 1}

    printed = output()
    assert printed =~ "precommit: failed"
    assert git(product, ["status", "--porcelain"]) == status
    assert File.read!(Path.join(product, "site.yml")) == "generated\n"
    assert File.read!(Path.join(product, "own.txt")) == "mine\n"

    ref = "refs/lagrange/upgrade/" <> binary_part(new, 0, 8)
    assert git(product, ["show", ref <> ":site.yml"]) == "rewritten"
    assert printed =~ ref
    assert printed =~ "site.yml"
  end

  @tag scenario: "platform/FR-349/S2"
  test "a file the run added is removed", %{product: product, new: new} do
    File.write!(Path.join(product, "add_file"), "")
    File.write!(Path.join(product, "fail_upgrade"), "")

    assert catch_exit(upgrade(product, [new])) == {:shutdown, 1}

    printed = output()
    refute File.exists?(Path.join(product, "lib/new.ex"))
    assert printed =~ "lib/new.ex"
    assert printed =~ "refs/lagrange/upgrade/" <> binary_part(new, 0, 8)
    assert File.read!(Path.join(product, "own.txt")) == "mine\n"
  end

  @tag scenario: "coding-loop/FR-10187/S2"
  test "a precommit red only in files the run did not touch keeps the raised pin", %{
    product: product,
    new: new
  } do
    File.write!(Path.join(product, "fail_precommit"), "")
    File.mkdir_p!(Path.join(product, ".gatehouse"))

    File.write!(
      Path.join(product, ".gatehouse/reds.jsonl"),
      ~s({"step":"credo","file":"lib/product.ex","line":1,"failure":"main"}\n)
    )

    upgrade(product, [new])

    assert File.read!(Path.join(product, "site.yml")) == "rewritten\n"
    assert refs(product) == ""
  end

  @tag scenario: "platform/FR-349/S3"
  test "a passing upgrade keeps its work", %{product: product, new: new} do
    upgrade(product, [new])

    assert File.read!(Path.join(product, "site.yml")) == "rewritten\n"
    assert refs(product) == ""
  end
end
