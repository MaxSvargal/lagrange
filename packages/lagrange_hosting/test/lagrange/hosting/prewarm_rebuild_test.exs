defmodule Lagrange.Hosting.PrewarmRebuildTest do
  @moduledoc """
  `sandbox/FR-302`: a dependency whose lock entry moved is rebuilt at the
  application's start, with the prebuilt set beside it.
  """
  use ExUnit.Case, async: true

  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Lagrange.Hosting.MixCommand
  alias Lagrange.Hosting.Schema

  @moduletag :tmp_dir
  @moduletag slow: "compiles a mix project and its git dependency twice"

  @old "0.7.6"
  @new "0.8.4"
  @requirement ">= 0.8.4 and < 1.0.0-0"

  setup %{tmp_dir: tmp} do
    dep = Path.join(tmp, "dep")
    app = Path.join(tmp, "app")
    prewarm = Path.join(tmp, "prewarm")

    File.mkdir_p!(dep)
    git!(dep, ["init", "-q"])
    for version <- [@old, @new], do: release!(dep, version)

    File.mkdir_p!(Path.join(app, "lib"))
    File.write!(Path.join(app, "lib/app.ex"), "defmodule App do end\n")

    ctx = %{app: app, dep: dep, prewarm: prewarm}

    requires!(ctx, @requirement, @new)
    sh!(app, "mix deps.get && mix compile")
    File.mkdir_p!(prewarm)
    for name <- ~w(mix.lock deps _build), do: sh!(app, "cp -a #{name} #{prewarm}/")
    File.rm_rf!(Path.join(app, "deps"))
    File.rm_rf!(Path.join(app, "_build"))
    File.rm!(Path.join(app, "mix.lock"))

    requires!(ctx, "~> #{@old}", @old)
    sh!(app, "mix deps.get && mix compile")
    assert built(ctx) == @old

    requires!(ctx, @requirement, @new)
    sh!(app, "mix deps.get")

    with_config(:lagrange_hosting, [{Schema, prewarm_dir: prewarm}])
    ctx
  end

  @tag subject: [
         "Lagrange.Hosting.Schema.prewarm_command/0/moved-lock-entry-rebuilds",
         "sandbox/FR-302/S1"
       ]
  test "a dependency whose lock entry moved rebuilds at the start", ctx do
    assert {_output, 0} = boot(ctx)
    assert built(ctx) == @new
  end

  @tag subject: [
         "Lagrange.Hosting.Schema.prewarm_command/0/merged-build-rebuilds",
         "sandbox/FR-302/S2"
       ]
  test "a build already merged with the prebuilt one rebuilds at the start", ctx do
    sh!(ctx.app, "cp -an #{ctx.prewarm}/_build/. _build/ || true")

    assert {_output, 0} = boot(ctx)
    assert built(ctx) == @new
  end

  @tag subject: "Lagrange.Hosting.Schema.prewarm_command/0/missing-dependency-taken-whole"
  test "a dependency the workspace lacks is taken whole from the prebuilt set", ctx do
    File.rm_rf!(Path.join(ctx.app, "deps"))
    File.rm_rf!(Path.join(ctx.app, "_build"))

    assert {_output, 0} = sh(ctx.app, Schema.prewarm_command())

    assert File.read!(app_file(ctx.app)) == File.read!(app_file(ctx.prewarm))
    assert File.read!(manifest(ctx.app)) == File.read!(manifest(ctx.prewarm))
  end

  defp boot(ctx) do
    sh(
      ctx.app,
      Enum.join(
        [Schema.prewarm_command(), MixCommand.command("mix deps.get"), "mix compile"],
        "\n"
      )
    )
  end

  defp requires!(ctx, requirement, tag) do
    File.write!(Path.join(ctx.app, "mix.exs"), """
    defmodule App.MixProject do
      use Mix.Project

      def project,
        do: [app: :app, version: "0.1.0", deps: [{:dep, #{inspect(requirement)}, git: #{inspect(ctx.dep)}, tag: "v#{tag}"}]]
    end
    """)
  end

  defp release!(dep, version) do
    File.write!(Path.join(dep, "mix.exs"), """
    defmodule Dep.MixProject do
      use Mix.Project
      def project, do: [app: :dep, version: "#{version}", deps: []]
    end
    """)

    File.mkdir_p!(Path.join(dep, "lib"))
    File.write!(Path.join(dep, "lib/dep.ex"), "defmodule Dep do def v, do: \"#{version}\" end\n")
    git!(dep, ["add", "-A"])
    git!(dep, ["commit", "-qm", version])
    git!(dep, ["tag", "v#{version}"])
  end

  defp built(ctx) do
    [_, version] = Regex.run(~r/\{vsn,"([^"]*)"\}/, File.read!(app_file(ctx.app)))
    version
  end

  defp app_file(root), do: Path.join(root, "_build/dev/lib/dep/ebin/dep.app")
  defp manifest(root), do: Path.join(root, "_build/dev/lib/dep/.mix/compile.elixir_scm")

  defp git!(dir, args) do
    identity = ~w(-c user.name=t -c user.email=t@t -c commit.gpgsign=false -c tag.gpgsign=false)
    {_output, 0} = System.cmd("git", identity ++ args, cd: dir, stderr_to_stdout: true)
  end

  defp sh!(dir, script) do
    assert {_output, 0} = sh(dir, script)
  end

  defp sh(dir, script) do
    System.cmd("sh", ["-c", script],
      cd: dir,
      env: [
        {"MIX_ENV", "dev"},
        {"MIX_DEPS_PATH", nil},
        {"MIX_BUILD_PATH", nil},
        {"MIX_LOCKFILE", nil},
        {"HEX_OFFLINE", "1"}
      ],
      stderr_to_stdout: true
    )
  end
end
