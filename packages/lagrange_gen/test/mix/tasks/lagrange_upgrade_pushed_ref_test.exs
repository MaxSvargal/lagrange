defmodule Mix.Tasks.Lagrange.UpgradePushedRefTest do
  @moduledoc """
  A pin bump moves only to a ref a branch or tag of the pin's `git:` URL
  holds (`platform/FR-272/S1` to `S3`). The fixture is a bare remote, a
  clone of it at `LAGRANGE_PATH` holding commit C on a branch the remote
  lacks, and a product pinned to the remote's commit A.
  """
  # protects: platform/FR-272
  # protects: platform/FR-278 a handed-off run reads the pin URL without the inherited redirect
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
    git!(kit, ["switch", "--quiet", "-c", "feature"])
    write(package, %{"lib/lagrange_fixture/c.ex" => "defmodule LagrangeFixture.C do\nend\n"})
    c = record(kit, "Add LagrangeFixture.C")

    product = Path.join(tmp, "product")

    write(product, %{
      "mix.exs" => """
      defmodule Product.MixProject do
        use Mix.Project

        def project,
          do: [app: :product, version: "0.1.0", deps: deps(), aliases: [precommit: ["compile"]]]

        defp deps do
          [
            {:lagrange, git: #{inspect(remote)}, ref: "#{a}", manager: :make, app: false, compile: false},
            {:lagrange_fixture, path: "deps/lagrange/packages/lagrange_fixture"}
          ]
        end
      end
      """,
      "lib/product.ex" => "defmodule Product do\n  def a, do: LagrangeFixture.a()\nend\n"
    })

    {_out, 0} =
      System.cmd("mix", ["deps.get"],
        cd: product,
        env: Enum.map(@cleared, &{&1, nil}),
        stderr_to_stdout: true
      )

    LagrangeTestKit.Env.with_env(%{"LAGRANGE_PATH" => kit})
    %{remote: remote, kit: kit, product: product, a: a, c: c}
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

  # The product's mix.exs, mix.lock and every file under deps/.
  defp tree(product) do
    for path <-
          [Path.join(product, "mix.exs"), Path.join(product, "mix.lock")] ++
            Path.wildcard(Path.join(product, "deps/**"), match_dot: true),
        File.regular?(path),
        into: %{},
        do: {path, :crypto.hash(:sha256, File.read!(path))}
  end

  @tag scenario: "platform/FR-272/S1"
  test "platform/FR-272/S1 an unpushed ref is refused before anything changes", ctx do
    before = tree(ctx.product)

    error =
      assert_raise Mix.Error, fn ->
        Mix.Tasks.Lagrange.Upgrade.run([ctx.c], root: ctx.product, shell: Mix.Shell.Process)
      end

    assert error.message =~ ctx.remote
    assert error.message =~ ctx.c
    assert error.message =~ "git -C #{ctx.kit} push #{ctx.remote} feature"
    assert tree(ctx.product) == before
  end

  @tag scenario: "platform/FR-272/S2"
  test "platform/FR-272/S2 a pushed ref passes the check", ctx do
    other = Path.join(ctx.tmp_dir, "other")
    git!(ctx.tmp_dir, ["clone", "--quiet", ctx.remote, other])
    git!(other, ["fetch", "--quiet", ctx.kit, "feature"])
    git!(other, ["push", "--quiet", "origin", "FETCH_HEAD:refs/heads/feature"])

    Mix.Tasks.Lagrange.Upgrade.run([ctx.c], root: ctx.product, shell: Mix.Shell.Process)

    printed = output()
    assert File.read!(Path.join(ctx.product, "mix.exs")) =~ ~s|ref: "#{ctx.c}"|
    refute printed =~ "is on no branch or tag"
    assert printed =~ "precommit: ok"
  end

  @tag scenario: "platform/FR-272/S3"
  test "platform/FR-272/S3 an unreachable remote is refused with its error", ctx do
    missing = Path.join(ctx.tmp_dir, "no-such-remote.git")
    mix_exs = Path.join(ctx.product, "mix.exs")
    File.write!(mix_exs, String.replace(File.read!(mix_exs), ctx.remote, missing))
    before = tree(ctx.product)

    error =
      assert_raise Mix.Error, fn ->
        Mix.Tasks.Lagrange.Upgrade.run([ctx.a], root: ctx.product, shell: Mix.Shell.Process)
      end

    assert error.message =~ missing
    assert error.message =~ "does not appear to be a git repository"
    assert tree(ctx.product) == before
  end

  # The hand-off's child: a BEAM of its own over this build, with the
  # environment a parent `mix lagrange.upgrade` gives it.
  defp handed_off!(ctx, env) do
    script = """
    Mix.start()
    Mix.Tasks.Lagrange.Upgrade.run([#{inspect(ctx.c)}, "--handed-off"], root: #{inspect(ctx.product)})
    """

    System.cmd("elixir", ["-e", script],
      cd: ctx.product,
      env:
        [{"ERL_LIBS", Path.join(Mix.Project.build_path(), "lib")} | env] ++
          for(name <- @cleared, not List.keymember?(env, name, 0), do: {name, nil}),
      stderr_to_stdout: true
    )
  end

  @tag scenario: "platform/FR-278/S1"
  test "platform/FR-278/S1 a handed-off run accepts the remote's main", ctx do
    other = Path.join(ctx.tmp_dir, "other")
    git!(ctx.tmp_dir, ["clone", "--quiet", ctx.remote, other])
    git!(other, ["fetch", "--quiet", ctx.kit, "feature"])
    git!(other, ["push", "--quiet", "origin", "FETCH_HEAD:refs/heads/main"])

    checkout = Path.join(ctx.product, "deps/lagrange")
    git!(checkout, ["fetch", "--quiet", "origin", "main"])
    git!(checkout, ["switch", "--quiet", "--detach", ctx.c])

    assert git!(checkout, ["for-each-ref", "--contains", ctx.c, "refs/heads"]) == ""

    {out, status} =
      handed_off!(ctx, [
        {"LAGRANGE_PATH", checkout},
        {"GIT_CONFIG_COUNT", "1"},
        {"GIT_CONFIG_KEY_0", "url.#{checkout}.insteadOf"},
        {"GIT_CONFIG_VALUE_0", ctx.remote}
      ])

    assert status == 0, out
    refute out =~ "is on no branch or tag"
    assert File.read!(Path.join(ctx.product, "mix.exs")) =~ ~s|ref: "#{ctx.c}"|
  end

  @tag subject: "platform/FR-272/ancestor-of-a-tip"
  test "a ref behind a tip the checkout lacks passes once that tip is fetched", ctx do
    other = Path.join(ctx.tmp_dir, "other")
    git!(ctx.tmp_dir, ["clone", "--quiet", ctx.remote, other])
    git!(other, ["fetch", "--quiet", ctx.kit, "feature"])
    git!(other, ["switch", "--quiet", "-c", "feature", "FETCH_HEAD"])

    write(other, %{
      "packages/lagrange_fixture/lib/lagrange_fixture/d.ex" =>
        "defmodule LagrangeFixture.D do\nend\n"
    })

    record(other, "Add LagrangeFixture.D")
    git!(other, ["push", "--quiet", "origin", "feature"])

    Mix.Tasks.Lagrange.Upgrade.run([ctx.c], root: ctx.product, shell: Mix.Shell.Process)

    assert File.read!(Path.join(ctx.product, "mix.exs")) =~ ~s|ref: "#{ctx.c}"|
    assert output() =~ "precommit: ok"
  end
end
