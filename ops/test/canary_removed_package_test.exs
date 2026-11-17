defmodule Ops.CanaryRemovedPackageTest do
  @moduledoc """
  A push that removes a package a canary product still names is refused,
  read from the products' `mix.exs` without building them (`testing/FR-1043`).
  """
  use ExUnit.Case, async: true

  # protects: testing/FR-1043

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @package_mix """
  defmodule LagrangePlatform.MixProject do
    use Mix.Project
    def project, do: [app: :lagrange_platform, version: "0.1.0"]
  end
  """

  @fixture_mix """
  defmodule Fixture.MixProject do
    use Mix.Project
    def project, do: [app: :fixture_inside_a_package, version: "0.1.0"]
  end
  """

  @naming_product """
  defmodule App.MixProject do
    use Mix.Project

    def project, do: [app: :app, version: "0.1.0", deps: deps()]

    defp deps do
      [
        {:lagrange_kernel, path: "../../lagrange/packages/lagrange_kernel"},
        {:lagrange_platform,
         path: "../../lagrange/packages/lagrange_platform", env: Mix.env()}
      ]
    end
  end
  """

  @commenting_product """
  defmodule App.MixProject do
    use Mix.Project

    def project, do: [app: :app, version: "0.1.0", deps: deps()]

    # {:lagrange_platform, path: "../../lagrange/packages/lagrange_platform"} moved into the kernel.
    defp deps, do: [{:lagrange_kernel, path: "../../lagrange/packages/lagrange_kernel"}]
  end
  """

  defp git!(dir, args) do
    identity = ["-c", "user.name=t", "-c", "user.email=t@t"]
    {_, 0} = System.cmd("git", identity ++ args, cd: dir, stderr_to_stdout: true)
  end

  defp write!(dir, files) do
    for {path, text} <- files do
      File.mkdir_p!(Path.dirname(Path.join(dir, path)))
      File.write!(Path.join(dir, path), text)
    end
  end

  defp commit!(dir, message) do
    git!(dir, ["add", "-A"])
    git!(dir, ["commit", "--quiet", "-m", message])
    {sha, 0} = System.cmd("git", ["rev-parse", "--short", "HEAD"], cd: dir)
    String.trim(sha)
  end

  @umbrella """
  defmodule Umbrella.MixProject do
    use Mix.Project
    def project, do: [apps_path: "apps", version: "0.1.0", deps: []]
  end
  """

  defp product(tmp, name, mix, files \\ %{}) do
    dir = Path.join(tmp, name)
    git!(tmp, ["init", "--quiet", "--initial-branch=main", dir])

    write!(
      dir,
      Map.merge(
        %{
          "mix.exs" => @umbrella,
          "apps/app/mix.exs" => mix,
          "test/fixtures/old/mix.exs" => @naming_product
        },
        files
      )
    )

    commit!(dir, "product")
    dir
  end

  # A Lagrange repository whose remote `main` holds `packages/lagrange_platform`
  # and whose pushed range deletes it.
  defp lagrange(tmp, products) do
    dir = Path.join(tmp, "lagrange")
    git!(tmp, ["init", "--quiet", "--initial-branch=main", dir])

    write!(dir, %{
      "packages/lagrange_platform/mix.exs" => @package_mix,
      "packages/lagrange_platform/test/fixtures/inner/mix.exs" => @fixture_mix,
      "packages/lagrange_kernel/mix.exs" => String.replace(@package_mix, "platform", "kernel"),
      "ops/canary.exs" => inspect(Map.new(products, &{&1.name, [git: &1.git, ref: "main"]})),
      ".gitignore" => "/tmp/\n"
    })

    commit!(dir, "base")
    git!(dir, ["update-ref", "refs/remotes/origin/main", "HEAD"])
    File.rm_rf!(Path.join(dir, "packages/lagrange_platform"))
    write!(dir, %{"packages/lagrange_kernel/lib/k.ex" => "defmodule K, do: nil\n"})
    removing = commit!(dir, "Remove the platform package")
    write!(dir, %{"README.md" => "after\n"})
    commit!(dir, "Later")
    {dir, removing}
  end

  defp printed do
    receive do
      {:mix_shell, _, [line]} -> [line | printed()]
    after
      0 -> []
    end
  end

  @tag scenario: "testing/FR-1043/S1"
  test "a removed package a product still names refuses the push, naming product, file, line, package and commit",
       %{tmp_dir: tmp} do
    app = product(tmp, "app", @naming_product)
    {lagrange, removing} = lagrange(tmp, [%{name: :app, git: app}])

    assert {:error, refusal} = Ops.Canary.report(lagrange, "0")
    assert refusal =~ "app apps/app/mix.exs:9 names lagrange_platform"
    assert refusal =~ removing
    refute refusal =~ "test/fixtures"
    refute refusal =~ "fixture_inside_a_package"
  end

  @tag scenario: "testing/FR-1043/S4"
  test "the refusal runs no product build and no git beyond fetching the sources",
       %{tmp_dir: tmp} do
    app = product(tmp, "app", @naming_product)
    {lagrange, _removing} = lagrange(tmp, [%{name: :app, git: app}])

    bin = Path.join(tmp, "bin")
    record = Path.join(tmp, "record")
    File.mkdir_p!(bin)

    for tool <- ["git", "mix"] do
      real = System.find_executable(tool)
      path = Path.join(bin, tool)

      File.write!(path, """
      #!/bin/sh
      echo "#{tool} $*" >> "#{record}"
      exec "#{real}" "$@"
      """)

      File.chmod!(path, 0o755)
    end

    ops = Path.expand("..", __DIR__)
    code = "IO.puts(inspect(Ops.Canary.report(#{inspect(lagrange)}, \"0\")))"

    {out, 0} =
      System.cmd(
        "sh",
        [
          "-c",
          ~s(PATH="$1:$PATH" exec "$2" run --no-compile --no-deps-check --no-start -e "$3"),
          "sh",
          bin,
          System.find_executable("mix"),
          code
        ],
        cd: ops,
        env: [{"MIX_ENV", "test"}],
        stderr_to_stdout: true
      )

    assert out =~ "app apps/app/mix.exs:9 names lagrange_platform"

    calls = record |> File.read!() |> String.split("\n", trim: true)
    refute Enum.any?(calls, &String.starts_with?(&1, "mix"))

    for "git " <> args <- calls do
      assert args =~
               ~r/(^| )(rev-parse|log|diff|ls-tree|show|cat-file|merge-base|rev-list|fetch|clone|init|remote|config|checkout|clean|reset|archive|--no-pager)( |$)/,
             "unexpected git call: git #{args}"
    end
  end

  @tag scenario: "testing/FR-1043/S2"
  test "a removed package no product names passes and is named as unused", %{tmp_dir: tmp} do
    app = product(tmp, "app", @commenting_product)
    {lagrange, removing} = lagrange(tmp, [%{name: :app, git: app}])

    assert {:skipped, "LAGRANGE_CANARY=0"} = Ops.Canary.report(lagrange, "0")

    assert Enum.any?(
             printed(),
             &(&1 =~ "lagrange_platform (removed by #{removing}) is named by no product")
           )
  end

  @tag scenario: "testing/FR-1043/S3"
  test "a product out of reach is unchecked and the refusal names only the products read",
       %{tmp_dir: tmp} do
    app = product(tmp, "app", @naming_product)
    gone = Path.join(tmp, "no-such-repo")
    {lagrange, _} = lagrange(tmp, [%{name: :app, git: app}, %{name: :gone, git: gone}])

    assert {:error, refusal} = Ops.Canary.report(lagrange, "0")
    assert refusal =~ "app apps/app/mix.exs:9 names lagrange_platform"
    refute refusal =~ "gone"
    assert Enum.any?(printed(), &(&1 =~ "gone: unchecked"))
  end

  @tag scenario: "testing/FR-1064/S1"
  test "an umbrella app whose directory starts with test is read and refuses the push",
       %{tmp_dir: tmp} do
    app = product(tmp, "app", @commenting_product, %{"apps/testkit/mix.exs" => @naming_product})
    {lagrange, _} = lagrange(tmp, [%{name: :app, git: app}])

    assert {:error, refusal} = Ops.Canary.report(lagrange, "0")
    assert refusal =~ "app apps/testkit/mix.exs:9 names lagrange_platform"
  end

  @tag scenario: "testing/FR-1064/S2"
  test "a mix.exs outside the root project and its apps_path is not the product",
       %{tmp_dir: tmp} do
    app = product(tmp, "app", @commenting_product, %{"fixtures/old/mix.exs" => @naming_product})
    {lagrange, removing} = lagrange(tmp, [%{name: :app, git: app}])

    assert {:skipped, "LAGRANGE_CANARY=0"} = Ops.Canary.report(lagrange, "0")

    assert Enum.any?(
             printed(),
             &(&1 =~ "lagrange_platform (removed by #{removing}) is named by no product")
           )
  end

  @tag subject: "testing/FR-1064/dynamic-apps-path"
  test "an apps_path that is not a literal is read as apps and the report says so",
       %{tmp_dir: tmp} do
    dynamic = String.replace(@umbrella, ~s("apps"), ~s[Path.join(".", "apps")])
    app = product(tmp, "app", @naming_product, %{"mix.exs" => dynamic})
    {lagrange, _} = lagrange(tmp, [%{name: :app, git: app}])

    assert {:error, refusal} = Ops.Canary.report(lagrange, "0")
    assert refusal =~ "app apps/app/mix.exs:9 names lagrange_platform"
    assert Enum.any?(printed(), &(&1 =~ ~s(app: apps_path is not a literal, read as "apps")))
  end

  @tag subject: "testing/FR-1043/no-removal"
  test "a range that removes no package skips the check", %{tmp_dir: tmp} do
    gone = Path.join(tmp, "no-such-repo")
    {lagrange, _} = lagrange(tmp, [%{name: :gone, git: gone}])
    git!(lagrange, ["update-ref", "refs/remotes/origin/main", "HEAD"])

    assert {:skipped, "LAGRANGE_CANARY=0"} = Ops.Canary.report(lagrange, "0")
    refute Enum.any?(printed(), &(&1 =~ "unchecked"))
  end
end
