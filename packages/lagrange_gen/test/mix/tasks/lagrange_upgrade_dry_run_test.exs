defmodule Mix.Tasks.Lagrange.UpgradeDryRunTest do
  @moduledoc "`platform/FR-100/S1` -- a dry run lists the rows the target drops that the product names."
  # protects: platform/FR-100
  # Sync: node_cwd -- the task reads the product from the working directory and LAGRANGE_PATH from the env
  use ExUnit.Case, async: false
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @cleared ~w(MIX_ENV MIX_DEPS_PATH MIX_BUILD_PATH MIX_BUILD_ROOT MIX_LOCKFILE MIX_TARGET LAGRANGE_PATH)

  @upgrader """
  defmodule Mix.Tasks.LagrangeFixture.Upgrade do
    use Mix.Task

    def run(_argv), do: :ok
    def steps, do: [{"abc123", &Function.identity/1, covers: ["fun LagrangeFixture.Api.gone/0"]}]
  end
  """

  setup %{tmp_dir: tmp} do
    framework = Path.join(tmp, "framework")
    package = Path.join(framework, "packages/lagrange_fixture")

    write(package, %{
      "mix.exs" =>
        ~s|defmodule LagrangeFixture.MixProject do\n  use Mix.Project\n  def project, do: [app: :lagrange_fixture, version: "0.1.0"]\nend\n|,
      "CHANGELOG.md" => "# Changelog\n\n## Unreleased\n",
      "api.snapshot" => snapshot(~w(gone kept))
    })

    old = record(framework, "Add the fixture package")

    write(package, %{
      "api.snapshot" => snapshot(~w(kept)),
      "CHANGELOG.md" =>
        "# Changelog\n\n## Unreleased\n\n### Breaking\n\n- `LagrangeFixture.Api.gone/0` is gone.\n"
    })

    new = record(framework, "Drop LagrangeFixture.Api.gone/0")
    product = Path.join(tmp, "product")

    write(product, %{
      "mix.exs" => """
      defmodule Product.MixProject do
        use Mix.Project

        def project, do: [app: :product, version: "0.1.0", deps: deps()]

        defp deps do
          [
            {:lagrange, git: #{inspect(framework)}, ref: "#{old}", manager: :make, app: false, compile: false},
            {:lagrange_fixture, path: "deps/lagrange/packages/lagrange_fixture"}
          ]
        end
      end
      """,
      "lib/product/a.ex" =>
        "defmodule Product.A do\n  def a, do: LagrangeFixture.Api.gone()\nend\n",
      "lib/product/b.ex" =>
        "defmodule Product.B do\n  def b, do: &LagrangeFixture.Api.gone/0\nend\n",
      "lib/product/c.ex" =>
        "defmodule Product.C do\n  def c, do: LagrangeFixture.Api.kept()\nend\n"
    })

    LagrangeTestKit.Env.with_env(
      Map.put(Map.new(@cleared, &{&1, nil}), "LAGRANGE_PATH", framework)
    )

    previous_shell = Mix.shell()
    Mix.shell(Mix.Shell.Process)
    on_exit(fn -> Mix.shell(previous_shell) end)

    %{framework: framework, package: package, product: product, new: new}
  end

  defp snapshot(funs) do
    "# The API of this package.\nmodule LagrangeFixture.Api\n" <>
      Enum.map_join(funs, &"fun LagrangeFixture.Api.#{&1}/0\n")
  end

  defp write(dir, files) do
    for {path, contents} <- files do
      File.mkdir_p!(Path.dirname(Path.join(dir, path)))
      File.write!(Path.join(dir, path), contents)
    end
  end

  defp record(repo, subject) do
    git =
      &System.cmd(
        "git",
        ["-c", "user.name=t", "-c", "user.email=t@t", "-c", "commit.gpgsign=false" | &1],
        cd: repo,
        stderr_to_stdout: true
      )

    if !File.dir?(Path.join(repo, ".git")), do: {_out, 0} = git.(["init", "--quiet"])
    {_out, 0} = git.(["add", "-A"])
    {_out, 0} = git.(["commit", "--quiet", "-m", subject])
    {sha, 0} = git.(["rev-parse", "HEAD"])
    String.trim(sha)
  end

  defp output do
    receive do
      {:mix_shell, _kind, [text]} -> text <> "\n" <> output()
    after
      0 -> ""
    end
  end

  defp tree(product) do
    for path <- Path.wildcard(Path.join(product, "**/*"), match_dot: true),
        File.regular?(path),
        into: %{},
        do: {path, File.read!(path)}
  end

  @tag scenario: "platform/FR-100/S1"
  test "a dry run names a dropped function, the two files calling it and no upgrader", %{
    product: product,
    new: new
  } do
    before = tree(product)
    File.cd!(product, fn -> Mix.Tasks.Lagrange.Upgrade.run([new, "--dry-run"]) end)

    assert tree(product) == before
    printed = output()

    assert printed =~
             "`fun LagrangeFixture.Api.gone/0` in lib/product/a.ex, lib/product/b.ex: no upgrader covers it"

    assert printed =~ "impact: planned"
    refute printed =~ "kept/0"
    refute printed =~ "lib/product/c.ex"
  end

  @tag subject: "platform/FR-100/an-upgrader-covering-the-row-is-named"
  test "a dropped row an upgrader covers says so", %{
    framework: framework,
    package: package,
    product: product
  } do
    write(package, %{"lib/mix/tasks/lagrange_fixture.upgrade.ex" => @upgrader})
    covered = record(framework, "Cover the drop")

    File.cd!(product, fn ->
      Mix.Tasks.Lagrange.Upgrade.run([covered, "--dry-run", "--json"])
    end)

    impact = Enum.find(JSON.decode!(output())["steps"], &(&1["step"] == "impact"))

    assert impact["rows"] == [
             %{
               "row" => "fun LagrangeFixture.Api.gone/0",
               "files" => ["lib/product/a.ex", "lib/product/b.ex"],
               "covered" => true
             }
           ]
  end
end
