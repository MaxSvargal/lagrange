defmodule LagrangeGen.FrameworkPinTest do
  @moduledoc """
  A product's Lagrange pin is on the framework's `main` (`platform/FR-277`).
  The fixture is a bare remote whose `main` holds commit A and whose branch
  `fix/x` holds C on top of it, a clone of it at `LAGRANGE_PATH`, and a
  product pinned to A.
  """
  # protects: platform/FR-277
  use ExUnit.Case, async: true
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @cleared ~w(MIX_ENV MIX_DEPS_PATH MIX_BUILD_PATH MIX_BUILD_ROOT MIX_LOCKFILE MIX_TARGET LAGRANGE_PATH)

  setup %{tmp_dir: tmp} do
    LagrangeTestKit.Env.with_env(Map.new(@cleared, &{&1, nil}))

    remote = Path.join(tmp, "remote.git")
    git!(tmp, ["init", "--quiet", "--bare", "--initial-branch=main", remote])
    kit = Path.join(tmp, "kit")
    git!(tmp, ["clone", "--quiet", remote, kit])
    package = Path.join(kit, "packages/lagrange_fixture")

    write(package, %{
      "mix.exs" =>
        ~s|defmodule LagrangeFixture.MixProject do\n  use Mix.Project\n  def project, do: [app: :lagrange_fixture, version: "0.1.0"]\nend\n|,
      "CHANGELOG.md" => "# Changelog\n\n## Unreleased\n",
      "lib/lagrange_fixture.ex" => "defmodule LagrangeFixture do\n  def a, do: :a\nend\n"
    })

    a = record(kit, "Add the fixture package")
    git!(kit, ["push", "--quiet", "origin", "HEAD:main"])
    git!(kit, ["switch", "--quiet", "-c", "fix/x"])
    write(package, %{"lib/lagrange_fixture/c.ex" => "defmodule LagrangeFixture.C do\nend\n"})
    c = record(kit, "Add LagrangeFixture.C")
    git!(kit, ["push", "--quiet", "origin", "fix/x"])

    %{tmp: tmp, remote: remote, kit: kit, a: a, c: c}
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

  defp output do
    receive do
      {:mix_shell, _kind, [text]} -> text <> "\n" <> output()
    after
      0 -> ""
    end
  end

  defp product(ctx) do
    product = Path.join(ctx.tmp, "product")

    write(product, %{
      "mix.exs" => """
      defmodule Product.MixProject do
        use Mix.Project

        def project,
          do: [app: :product, version: "0.1.0", deps: deps(), aliases: [precommit: ["compile"]]]

        defp deps do
          [
            {:lagrange, git: #{inspect(ctx.remote)}, ref: "#{ctx.a}", manager: :make, app: false, compile: false},
            {:lagrange_fixture, path: "deps/lagrange/packages/lagrange_fixture"}
          ]
        end
      end
      """,
      "lib/product.ex" => "defmodule Product do\n  def a, do: LagrangeFixture.a()\nend\n"
    })

    product
  end

  @tag scenario: "platform/FR-277/S1"
  test "platform/FR-277/S1 a bump to an unmerged branch warns and goes on", ctx do
    product = product(ctx)

    {_out, 0} =
      System.cmd("mix", ["deps.get"],
        cd: product,
        env: Gatehouse.Tests.ChildEnv.env(Enum.map(@cleared, &{&1, nil})),
        stderr_to_stdout: true
      )

    LagrangeTestKit.Env.with_env(%{"LAGRANGE_PATH" => ctx.kit})

    Mix.Tasks.Lagrange.Upgrade.run([ctx.c, "--dry-run"],
      root: product,
      shell: Mix.Shell.Process
    )

    printed = output()
    assert printed =~ "warning: the Lagrange pin #{ctx.c} is not on the framework's main"
    assert printed =~ "origin/fix/x"
    assert printed =~ "framework pin: reported"
  end

  defp pinned(ctx, name, lock) do
    root = Path.join(ctx.tmp, name)
    File.mkdir_p!(root)
    if lock, do: Mix.Dep.Lock.write(lock, file: Path.join(root, "mix.lock"))
    git!(ctx.tmp, ["clone", "--quiet", ctx.remote, Path.join(root, "deps/lagrange")])
    root
  end

  defp git_lock(ctx, sha), do: %{lagrange: {:git, ctx.remote, sha, [ref: sha]}}

  @tag scenario: "platform/FR-277/S2"
  test "platform/FR-277/S2 prepush refuses an unmerged pin", ctx do
    root = pinned(ctx, "unmerged", git_lock(ctx, ctx.c))

    assert [finding] = LagrangeGen.FrameworkPin.Check.findings(root)
    assert finding.blocking
    assert finding.file == "mix.lock"
    assert finding.message =~ ctx.c
    assert finding.message =~ "fix/x"
  end

  @tag scenario: "platform/FR-277/S3"
  test "platform/FR-277/S3 a pin on main, and a path pin, pass", ctx do
    assert [] =
             LagrangeGen.FrameworkPin.Check.findings(pinned(ctx, "on-main", git_lock(ctx, ctx.a)))

    assert [] = LagrangeGen.FrameworkPin.Check.findings(pinned(ctx, "by-path", nil))
  end

  test "a bump to a commit of main prints no warning", ctx do
    assert {:ok, nil} = LagrangeGen.FrameworkPin.check(ctx.kit, ctx.a)
    assert {:off_main, ["origin/fix/x"], nil} = LagrangeGen.FrameworkPin.check(ctx.kit, ctx.c)
  end
end
