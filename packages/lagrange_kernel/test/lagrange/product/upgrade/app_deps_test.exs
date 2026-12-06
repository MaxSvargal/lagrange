defmodule Lagrange.Product.Upgrade.AppDepsTest do
  @moduledoc """
  An app `mix.exs` takes each Lagrange package with one call
  (`platform/FR-318/S1`, `S2`, `S4`).
  """
  # protects: platform/FR-318
  use ExUnit.Case, async: true

  alias Lagrange.Product.Upgrade.AppDeps

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @cleared ~w(MIX_ENV MIX_DEPS_PATH MIX_BUILD_PATH MIX_BUILD_ROOT MIX_LOCKFILE MIX_TARGET LAGRANGE_PATH)

  @attribute """
  defmodule Engine.MixProject do
    use Mix.Project

    @lagrange System.get_env("LAGRANGE_PATH") || Path.expand("../../deps/lagrange", __DIR__)

    def project, do: [app: :engine, version: "0.1.0", deps: deps()]

    defp deps do
      [
        {:lagrange_engine, path: "\#{@lagrange}/packages/lagrange_engine", env: Mix.env(), only: :test},
        {:lagrange_storage, path: "\#{@lagrange}/packages/lagrange_storage", env: Mix.env()}
      ]
    end
  end
  """

  @tag subject: "platform/FR-318/S1"
  test "platform/FR-318/S1 the upgrade rewrites an attribute form" do
    {updated, []} = AppDeps.rewrite("apps/engine/mix.exs", @attribute)

    assert updated =~ "{:lagrange_engine, lagrange(:lagrange_engine) ++ [only: :test]}"
    assert updated =~ "{:lagrange_storage, lagrange(:lagrange_storage)}"
    refute updated =~ "@lagrange"
    assert length(Regex.scan(~r/defp lagrange\(/, updated)) == 1
    assert {^updated, []} = AppDeps.rewrite("apps/engine/mix.exs", updated)
  end

  @tag subject: "platform/FR-318/S1/call-form"
  test "platform/FR-318/S1 the call form of the README is rewritten and its function replaced" do
    source = """
    defmodule Engine.MixProject do
      use Mix.Project

      def project, do: [app: :engine, version: "0.1.0", deps: deps()]

      defp deps, do: [{:lagrange_engine, path: lagrange("lagrange_engine"), env: Mix.env()}]

      defp lagrange(package),
        do: Path.join([System.get_env("LAGRANGE_PATH") || "deps/lagrange", "packages", package])
    end
    """

    {updated, []} = AppDeps.rewrite("mix.exs", source)

    assert updated =~ "{:lagrange_engine, lagrange(:lagrange_engine)}"
    assert length(Regex.scan(~r/defp lagrange\(/, updated)) == 1
    refute updated =~ "defp lagrange(package)"
    assert {^updated, []} = AppDeps.rewrite("mix.exs", updated)
  end

  @tag subject: "platform/FR-318/S1/env"
  test "platform/FR-318/S1 a line keeps its own env: none stays none, Mix.env() and others are kept" do
    source = """
    defmodule Engine.MixProject do
      use Mix.Project

      @lagrange System.get_env("LAGRANGE_PATH") || Path.expand("../../deps/lagrange", __DIR__)

      def project, do: [app: :engine, version: "0.1.0", deps: deps()]

      defp deps do
        [
          {:lagrange_app, path: "\#{@lagrange}/packages/lagrange_app"},
          {:lagrange_gen, path: "\#{@lagrange}/packages/lagrange_gen"},
          {:lagrange_engine, path: "\#{@lagrange}/packages/lagrange_engine", env: Mix.env()},
          {:lagrange_test_kit, path: "\#{@lagrange}/packages/lagrange_test_kit", only: [:dev, :test], runtime: false},
          {:lagrange_pinned, path: "\#{@lagrange}/packages/lagrange_pinned", env: :test}
        ]
      end
    end
    """

    {updated, []} = AppDeps.rewrite("apps/engine/mix.exs", source)
    deps = evaluated_deps(updated)

    for {name, opts} <- deps, name in ~w(lagrange_app lagrange_gen lagrange_test_kit)a do
      refute Keyword.has_key?(opts, :env), "#{name} gained an env"
    end

    assert deps[:lagrange_engine][:env] == Mix.env()
    assert deps[:lagrange_pinned][:env] == :test
    assert deps[:lagrange_test_kit][:only] == [:dev, :test]
    assert deps[:lagrange_test_kit][:runtime] == false
    assert deps[:lagrange_app][:path] =~ ~r{deps/lagrange/packages/lagrange_app\z}

    assert Enum.all?(deps, fn {_name, opts} ->
             Keyword.keys(opts) == Enum.uniq(Keyword.keys(opts))
           end)

    assert {^updated, []} = AppDeps.rewrite("apps/engine/mix.exs", updated)
  end

  @tag subject: "platform/FR-318/S2"
  test "platform/FR-318/S2 the call follows LAGRANGE_PATH", %{tmp_dir: tmp} do
    root = Path.join(tmp, "product")
    clone = Path.join(tmp, "clone")
    {updated, []} = AppDeps.rewrite("apps/engine/mix.exs", @attribute)

    for base <- [Path.join(root, "deps/lagrange"), clone],
        package <- ~w(lagrange_engine lagrange_storage) do
      write(Path.join(base, "packages/#{package}/mix.exs"), """
      defmodule #{Macro.camelize(package)}.MixProject do
        use Mix.Project
        def project, do: [app: :#{package}, version: "0.1.0"]
      end
      """)
    end

    write(Path.join(root, "apps/engine/mix.exs"), updated)
    app = Path.join(root, "apps/engine")

    {with_variable, 0} = mix(app, ["deps"], [{"LAGRANGE_PATH", clone}])
    assert with_variable =~ Path.join(clone, "packages/lagrange_storage")

    {without, 0} = mix(app, ["deps"], [])
    assert without =~ Path.join(root, "deps/lagrange/packages/lagrange_storage")
  end

  @tag subject: "platform/FR-318/S4"
  test "platform/FR-318/S4 a path through a variable is kept and named" do
    source = """
    defmodule Engine.MixProject do
      use Mix.Project

      def project, do: [app: :engine, version: "0.1.0", deps: deps()]

      defp deps do
        dir = System.get_env("ENGINE_DIR")
        [{:lagrange_engine, path: dir}]
      end
    end
    """

    {updated, [notice]} = AppDeps.rewrite("apps/engine/mix.exs", source)

    assert updated == source
    assert notice =~ "apps/engine/mix.exs:8"
    assert notice =~ "lagrange_engine"
  end

  defp write(path, content) do
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, content)
  end

  defp mix(dir, args, env),
    do:
      System.cmd("mix", args,
        cd: dir,
        env: Gatehouse.Tests.ChildEnv.env(Enum.map(@cleared, &{&1, nil}) ++ env),
        stderr_to_stdout: true
      )

  defp evaluated_deps(source) do
    module = Module.concat(__MODULE__, "Eval#{System.unique_integer([:positive])}")

    source =
      source
      |> String.replace("Engine.MixProject", inspect(module))
      |> String.replace("use Mix.Project\n", "")
      |> String.replace("__DIR__", ~s("/product/apps/engine"))

    Code.compile_string(source)
    module.project()[:deps]
  end
end
