defmodule Mix.Tasks.Lagrange.UpgradeRootPinTest do
  @moduledoc """
  The pin command reads and bumps a root pin written through
  `lagrange_source/1` (`platform/FR-271/S5`). The fixture is a bare remote
  holding commits A and B, and a product pinned to A in that form with
  `LAGRANGE_PATH` unset.
  """
  # protects: platform/FR-271
  # Sync: node_cwd -- the task reads the product from the working directory and LAGRANGE_PATH from the env
  use ExUnit.Case, async: false
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @cleared ~w(MIX_ENV MIX_DEPS_PATH MIX_BUILD_PATH MIX_BUILD_ROOT MIX_LOCKFILE MIX_TARGET LAGRANGE_PATH)

  @function """
    defp lagrange_source(pin) do
      case System.get_env("LAGRANGE_PATH") do
        nil -> pin ++ [manager: :make, app: false, compile: false]
        path -> [path: path, manager: :make, app: false, compile: false]
      end
    end
  """

  setup %{tmp_dir: tmp} do
    LagrangeTestKit.Env.with_env(Map.new(@cleared, &{&1, nil}))
    previous_shell = Mix.shell()
    Mix.shell(Mix.Shell.Process)
    on_exit(fn -> Mix.shell(previous_shell) end)

    remote = Path.join(tmp, "remote.git")
    git!(tmp, ["init", "--quiet", "--bare", "--initial-branch=main", remote])
    framework = Path.join(tmp, "framework")
    git!(tmp, ["clone", "--quiet", remote, framework])
    package = Path.join(framework, "packages/lagrange_fixture")

    write(package, %{
      "mix.exs" =>
        ~s|defmodule LagrangeFixture.MixProject do\n  use Mix.Project\n  def project, do: [app: :lagrange_fixture, version: "0.1.0"]\nend\n|,
      "CHANGELOG.md" => "# Changelog\n\n## Unreleased\n",
      "lib/lagrange_fixture.ex" => "defmodule LagrangeFixture do\n  def a, do: :a\nend\n"
    })

    a = record(framework, "Add the fixture package")
    write(package, %{"lib/lagrange_fixture/b.ex" => "defmodule LagrangeFixture.B do\nend\n"})
    b = record(framework, "Add LagrangeFixture.B")
    git!(framework, ["push", "--quiet", "origin", "HEAD:main"])

    product = Path.join(tmp, "product")

    write(product, %{
      "mix.exs" => """
      defmodule Product.MixProject do
        use Mix.Project

        def project,
          do: [app: :product, version: "0.1.0", deps: deps(), aliases: [precommit: ["compile"]]]

        defp deps do
          [
            {:lagrange, lagrange_source(git: #{inspect(remote)}, ref: "#{a}")},
            {:lagrange_fixture, path: "deps/lagrange/packages/lagrange_fixture"}
          ]
        end

      #{@function}end
      """,
      "lib/product.ex" => "defmodule Product do\n  def a, do: LagrangeFixture.a()\nend\n"
    })

    {out, status} =
      System.cmd("mix", ["deps.get"],
        cd: product,
        env: Enum.map(@cleared, &{&1, nil}),
        stderr_to_stdout: true
      )

    assert status == 0, out
    %{remote: remote, framework: framework, product: product, a: a, b: b}
  end

  defp git!(dir, args) do
    {out, status} =
      System.cmd("git", ["-c", "user.name=t", "-c", "user.email=t@t" | args],
        cd: dir,
        stderr_to_stdout: true
      )

    assert status == 0, out
    out
  end

  defp write(dir, files) do
    for {path, contents} <- files do
      File.mkdir_p!(Path.dirname(Path.join(dir, path)))
      File.write!(Path.join(dir, path), contents)
    end
  end

  defp record(repo, subject) do
    git!(repo, ["add", "-A"])
    git!(repo, ["commit", "--quiet", "-m", subject])
    repo |> git!(["rev-parse", "HEAD"]) |> String.trim()
  end

  @tag scenario: "platform/FR-271/S5"
  test "platform/FR-271/S5 the pin command reads and bumps the new form", ctx do
    File.cd!(ctx.product, fn -> Mix.Tasks.Lagrange.Upgrade.run([ctx.b]) end)

    mix_exs = File.read!(Path.join(ctx.product, "mix.exs"))

    assert mix_exs =~
             ~s|{:lagrange, lagrange_source(git: #{inspect(ctx.remote)}, ref: "#{ctx.b}")}|

    assert mix_exs =~ @function
    assert File.read!(Path.join(ctx.product, "mix.lock")) =~ ctx.b
  end

  @tag subject: "platform/FR-271/S5/with-a-kit-set"
  test "with LAGRANGE_PATH set the bump still moves the lock's git pin", ctx do
    LagrangeTestKit.Env.with_env(%{"LAGRANGE_PATH" => ctx.framework})
    lock = Path.join(ctx.product, "mix.lock")
    before = File.read!(lock)

    File.cd!(ctx.product, fn -> Mix.Tasks.Lagrange.Upgrade.run([ctx.b]) end)

    assert File.read!(lock) == String.replace(before, ctx.a, ctx.b)
    assert File.read!(Path.join(ctx.product, "mix.exs")) =~ ~s|ref: "#{ctx.b}"|
  end
end
