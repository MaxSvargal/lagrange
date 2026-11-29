defmodule Mix.Tasks.LagrangeWebKitSourcesTest do
  @moduledoc """
  A product reaches a kit's assets through its dependency paths, and its
  Tailwind sources come from a written file (`platform/FR-321`).
  """
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp put(path, body) do
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp package(dir, app, lib \\ %{}) do
    module = Macro.camelize(Atom.to_string(app))

    put(Path.join(dir, "mix.exs"), """
    defmodule #{module}.MixProject do
      use Mix.Project
      def project, do: [app: #{inspect(app)}, version: "0.1.0"]
    end
    """)

    for {file, body} <- lib, do: put(Path.join([dir, "lib", file]), body)
  end

  defp umbrella(dir) do
    put(Path.join(dir, "mix.exs"), """
    defmodule Root.MixProject do
      use Mix.Project
      def project, do: [apps_path: "apps", version: "0.1.0", deps: []]
    end
    """)

    put(Path.join(dir, "apps/web/mix.exs"), """
    defmodule Web.MixProject do
      use Mix.Project

      def project,
        do: [
          app: :web,
          version: "0.1.0",
          deps_path: "../../deps",
          config_path: "../../config/config.exs",
          deps: [{:lagrange_web_kit, path: lagrange("lagrange_web_kit")}]
        ]

      defp lagrange(package),
        do:
          Path.join([
            System.get_env("LAGRANGE_PATH") || Path.expand("../../deps/lagrange", __DIR__),
            "packages",
            package
          ])
    end
    """)

    put(Path.join(dir, "config/config.exs"), """
    import Config

    config :esbuild,
      web: [args: ["--alias:lagrange_web_kit=\#{Mix.Project.deps_paths()[:lagrange_web_kit]}/assets"]]
    """)

    package(Path.join(dir, "deps/lagrange/packages/lagrange_web_kit"), :lagrange_web_kit)
    package(Path.join(dir, "clone/packages/lagrange_web_kit"), :lagrange_web_kit)
  end

  defp alias_arg(dir, checkout) do
    script =
      ~S|Mix.start(); Mix.Project.in_project(:root, ".", fn _ -> [args: [arg]] = Config.Reader.read!("config/config.exs", env: :dev)[:esbuild][:web]; IO.write(arg) end)|

    {out, 0} =
      System.cmd(System.find_executable("elixir"), ["-e", script],
        cd: dir,
        env: [{"LAGRANGE_PATH", checkout}, {"MIX_ENV", "dev"}, {"MIX_DEPS_PATH", nil}]
      )

    out
  end

  @tag subject: "platform/FR-321/S1"
  test "the alias follows the checkout", %{tmp_dir: dir} do
    umbrella(dir)
    clone = Path.join(dir, "clone")

    assert alias_arg(dir, clone) ==
             "--alias:lagrange_web_kit=#{clone}/packages/lagrange_web_kit/assets"

    assert alias_arg(dir, nil) ==
             "--alias:lagrange_web_kit=#{dir}/deps/lagrange/packages/lagrange_web_kit/assets"
  end

  defp app(dir) do
    packages = Path.join(dir, "packages")

    package(Path.join(packages, "lagrange_web_kit"), :lagrange_web_kit, %{
      "lagrange_web/shell.html.heex" => "<div class=\"p-4\"></div>\n"
    })

    package(Path.join(packages, "lagrange_admin_kit"), :lagrange_admin_kit, %{
      "lagrange_admin_web/layout.ex" =>
        "defmodule LagrangeAdminWeb.Layout do\n  def page(assigns), do: ~H\"<main></main>\"\nend\n"
    })

    package(Path.join(packages, "lagrange_engine"), :lagrange_engine, %{
      "lagrange/engine.ex" => "defmodule Lagrange.Engine do\nend\n"
    })

    app = Path.join(dir, "shop")

    put(Path.join(app, "mix.exs"), """
    defmodule Shop.MixProject do
      use Mix.Project

      def project,
        do: [
          app: :shop,
          version: "0.1.0",
          deps: [
            {:lagrange_web_kit, path: "../packages/lagrange_web_kit"},
            {:lagrange_admin_kit, path: "../packages/lagrange_admin_kit"},
            {:lagrange_engine, path: "../packages/lagrange_engine"}
          ]
        ]
    end
    """)

    put(Path.join(app, "assets/css/app.css"), "@import \"tailwindcss\";\n")
    app
  end

  defp sources(app) do
    ebin = Path.dirname(:code.which(Mix.Tasks.LagrangeWebKit.Sources))

    script =
      ~S|Mix.start(); Mix.Project.in_project(:shop, ".", fn _ -> Mix.Task.run("lagrange_web_kit.sources") end)|

    {_out, 0} =
      System.cmd(System.find_executable("elixir"), ["-pa", ebin, "-e", script],
        cd: app,
        env: [{"MIX_ENV", "dev"}, {"MIX_DEPS_PATH", nil}],
        stderr_to_stdout: true
      )

    Path.join(app, "assets/css/lagrange_sources.css")
  end

  @tag subject: "platform/FR-321/S2"
  test "the sources file names each templated dependency", %{tmp_dir: dir} do
    app = app(dir)
    file = sources(app)
    css = Path.dirname(file)

    resolved =
      for [_, source] <- Regex.scan(~r/@source "([^"]+)";/, File.read!(file)),
          do: Path.expand(source, css)

    assert resolved == [
             Path.join(dir, "packages/lagrange_admin_kit/lib"),
             Path.join(dir, "packages/lagrange_web_kit/lib")
           ]
  end

  @tag subject: "platform/FR-321/S3"
  test "an unchanged file is not rewritten", %{tmp_dir: dir} do
    app = app(dir)
    file = sources(app)
    File.touch!(file, {{2000, 1, 1}, {0, 0, 0}})

    sources(app)

    assert File.stat!(file).mtime == {{2000, 1, 1}, {0, 0, 0}}
  end
end
