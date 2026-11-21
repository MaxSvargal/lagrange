defmodule Lagrange.Product.UpgradeRootPinTest do
  @moduledoc """
  A product's root pin goes through `lagrange_source/1`, so a set
  `LAGRANGE_PATH` builds on a kit checkout with the lock untouched
  (`platform/FR-271/S1` to `S3`). The fixture is a framework repository with
  commits A and B, a clone of it at B, and a product pinned to A whose
  literal pin the upgrade rewrites.
  """
  # protects: platform/FR-271
  # Sync: node_cwd -- the upgrade reads the product from the working directory, which the test changes
  use ExUnit.Case, async: false

  alias Lagrange.Product.Upgrade.RootPin

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @cleared ~w(MIX_ENV MIX_DEPS_PATH MIX_BUILD_PATH MIX_BUILD_ROOT MIX_LOCKFILE MIX_TARGET LAGRANGE_PATH)

  setup %{tmp_dir: tmp} do
    framework = Path.join(tmp, "framework")
    package = Path.join(framework, "packages/lagrange_fixture")

    write(package, %{
      "mix.exs" =>
        ~s|defmodule LagrangeFixture.MixProject do\n  use Mix.Project\n  def project, do: [app: :lagrange_fixture, version: "0.1.0"]\nend\n|,
      "lib/lagrange_fixture.ex" => "defmodule LagrangeFixture do\n  def a, do: :a\nend\n"
    })

    a = record(framework, "Add the fixture package")
    write(package, %{"lib/lagrange_fixture/b.ex" => "defmodule LagrangeFixture.B do\nend\n"})
    b = record(framework, "Add LagrangeFixture.B")
    kit = Path.join(tmp, "kit")
    {_out, 0} = System.cmd("git", ["clone", "--quiet", framework, kit], stderr_to_stdout: true)

    product = Path.join(tmp, "product")
    write(product, %{"mix.exs" => literal(framework, a)})
    %{framework: framework, kit: kit, product: product, a: a, b: b}
  end

  defp literal(url, ref) do
    """
    defmodule Product.MixProject do
      use Mix.Project

      def project, do: [app: :product, version: "0.1.0", deps: deps()]

      defp deps do
        [
          {:lagrange, git: #{inspect(url)}, ref: #{inspect(ref)}, manager: :make, app: false, compile: false},
          {:lagrange_fixture, path: lagrange("lagrange_fixture")}
        ]
      end

      defp lagrange(package),
        do: Path.join([System.get_env("LAGRANGE_PATH") || Path.expand("deps/lagrange", __DIR__), "packages", package])
    end
    """
  end

  defp write(dir, files) do
    for {path, contents} <- files do
      File.mkdir_p!(Path.dirname(Path.join(dir, path)))
      File.write!(Path.join(dir, path), contents)
    end
  end

  defp record(repo, subject) do
    git =
      &System.cmd("git", ["-c", "user.name=t", "-c", "user.email=t@t" | &1],
        cd: repo,
        stderr_to_stdout: true
      )

    if !File.dir?(Path.join(repo, ".git")),
      do: {_out, 0} = git.(["init", "-b", "main", "--quiet"])

    {_out, 0} = git.(["add", "-A"])
    {_out, 0} = git.(["commit", "--quiet", "-m", subject])
    {sha, 0} = git.(["rev-parse", "HEAD"])
    String.trim(sha)
  end

  defp mix(product, args, env),
    do:
      System.cmd("mix", args,
        cd: product,
        env: Enum.map(@cleared, &{&1, nil}) ++ env,
        stderr_to_stdout: true
      )

  defp upgrade(product) do
    File.cd!(product, fn ->
      Igniter.new()
      |> Igniter.compose_task("lagrange_kernel.upgrade", ["old", "new"])
      |> Igniter.do_or_dry_run(yes: true)
    end)
  end

  # The product rewritten by the root-pin step alone, with the lock its git pin writes.
  defp rewritten(ctx) do
    File.cd!(ctx.product, fn ->
      Igniter.new() |> RootPin.migrate() |> Igniter.do_or_dry_run(yes: true)
    end)

    {out, status} = mix(ctx.product, ["deps.get"], [])
    assert status == 0, out
    ctx.product
  end

  @tag scenario: "platform/FR-271/S1"
  test "platform/FR-271/S1 a local kit checkout builds with no lock mismatch", ctx do
    product = rewritten(ctx)
    File.rm_rf!(Path.join(product, "deps/lagrange"))
    {_out, 0} = System.cmd("git", ["-C", ctx.kit, "checkout", "--quiet", ctx.b])
    lock = File.read!(Path.join(product, "mix.lock"))

    for args <- [["deps.get"], ["deps.loadpaths"]] do
      {out, status} = mix(product, args, [{"LAGRANGE_PATH", ctx.kit}])
      assert status == 0, out
    end

    assert File.read!(Path.join(product, "mix.lock")) == lock
    refute File.exists?(Path.join(product, "deps/lagrange"))
  end

  @tag scenario: "platform/FR-271/S2"
  test "platform/FR-271/S2 without the variable the pin is the git dependency", ctx do
    product = rewritten(ctx)

    {head, 0} =
      System.cmd("git", ["-C", Path.join(product, "deps/lagrange"), "rev-parse", "HEAD"])

    assert String.trim(head) == ctx.a
    lock = File.read!(Path.join(product, "mix.lock"))
    assert lock =~ ~s|"lagrange": {:git, #{inspect(ctx.framework)}, "#{ctx.a}"|
  end

  @tag scenario: "platform/FR-271/S3"
  test "platform/FR-271/S3 the upgrade rewrites a literal pin", ctx do
    upgrade(ctx.product)
    mix_exs = File.read!(Path.join(ctx.product, "mix.exs"))

    assert String.replace(mix_exs, ~r/\s+/, "") =~
             ~s|{:lagrange,lagrange_source(git:#{inspect(ctx.framework)},ref:"#{ctx.a}")}|

    assert length(Regex.scan(~r/defp lagrange_source\(/, mix_exs)) == 1
    assert Code.format_string!(mix_exs) |> IO.iodata_to_binary() == String.trim_trailing(mix_exs)

    upgrade(ctx.product)
    assert File.read!(Path.join(ctx.product, "mix.exs")) == mix_exs
  end

  @tag subject: "Lagrange.Product.Upgrade.RootPin/an-expression-pin-is-named"
  test "a pin built from an expression is left as written and named", ctx do
    mix_exs = Path.join(ctx.product, "mix.exs")

    pinned =
      String.replace(File.read!(mix_exs), ~r/\{:lagrange, git: [^}]*\}/, "{:lagrange, @pin}")

    File.write!(mix_exs, pinned)

    notices =
      File.cd!(ctx.product, fn ->
        igniter = RootPin.migrate(Igniter.new())
        Igniter.do_or_dry_run(igniter, yes: true)
        igniter.notices
      end)

    assert File.read!(mix_exs) == pinned
    assert [notice] = notices
    assert notice =~ "mix.exs:8"
    assert notice =~ "lagrange_source("
  end

  @tag subject: "Lagrange.Product.Upgrade.RootPin/other-build-options-are-named"
  test "a pin whose build options differ is left as written and named", ctx do
    mix_exs = Path.join(ctx.product, "mix.exs")
    pinned = String.replace(File.read!(mix_exs), "compile: false", "compile: true")
    File.write!(mix_exs, pinned)

    notices =
      File.cd!(ctx.product, fn ->
        igniter = RootPin.migrate(Igniter.new())
        Igniter.do_or_dry_run(igniter, yes: true)
        igniter.notices
      end)

    assert File.read!(mix_exs) == pinned
    assert [notice] = notices
    assert notice =~ "mix.exs:8"
  end
end
