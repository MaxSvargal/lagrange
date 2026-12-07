defmodule Lagrange.BoundaryTest do
  use ExUnit.Case, async: true

  defmodule ChildEnv do
    @moduledoc "The gate variables `Gatehouse.Tests.ChildEnv` clears, for a package that does not depend on gatehouse."
    @cleared ~w(LAGRANGE_GATE LAGRANGE_TEST_KIT_MOUNT GATEHOUSE_TEST_PASSES MIX_TEST_PARTITION)

    def env(extra), do: Enum.map(@cleared, &{&1, nil}) ++ extra
  end

  @moduletag tmp_dir: "run-#{System.pid()}"
  @moduletag timeout: 300_000

  @boundary_source Path.expand("../../lib/lagrange/boundary.ex", __DIR__)

  defp project(app, deps) do
    deps =
      Enum.join(
        [~s({:boundary, path: "#{Mix.Project.deps_paths().boundary}", runtime: false}) | deps],
        ", "
      )

    """
    defmodule #{Macro.camelize(Atom.to_string(app))}.MixProject do
      use Mix.Project

      def project do
        [
          app: :#{app},
          version: "0.0.0",
          compilers: [:boundary | Mix.compilers()],
          deps: [#{deps}]
        ]
      end
    end
    """
  end

  defp package(root, name, mix, files) do
    dir = Path.join(root, name)
    File.mkdir_p!(Path.join(dir, "lib"))
    File.write!(Path.join(dir, "mix.exs"), mix)

    for {path, text} <- files do
      File.mkdir_p!(Path.dirname(Path.join(dir, path)))
      File.write!(Path.join(dir, path), text)
    end

    dir
  end

  defp ledger(tier) do
    """
    defmodule ScratchCore.Ledger do
      @moduledoc "The kernel's ledger."
      @moduledoc tier: #{inspect(tier)}

      def balance, do: 0
    end
    """
  end

  defp packages(root, tier) do
    package(root, "boundary_kit", project(:boundary_kit, []), %{
      "lib/lagrange/boundary.ex" => File.read!(@boundary_source)
    })

    package(
      root,
      "scratch_core",
      project(:scratch_core, [~s({:boundary_kit, path: "../boundary_kit"})]),
      %{
        "lib/scratch_core.ex" => """
        defmodule ScratchCore do
          @moduledoc "The kernel."
          @moduledoc tier: :public

          use Lagrange.Boundary
        end
        """,
        "lib/scratch_core/ledger.ex" => ledger(tier),
        "lib/scratch_core/optional.ex" => """
        if Code.ensure_loaded?(ScratchMissing.Dependency) do
          defmodule ScratchCore.Optional do
            @moduledoc "Compiled only beside a dependency the kernel does not have."
            @moduledoc tier: :public
          end
        end
        """
      }
    )

    package(
      root,
      "scratch_web",
      project(:scratch_web, [~s({:scratch_core, path: "../scratch_core"})]),
      %{
        "lib/scratch_web.ex" => """
        defmodule ScratchWeb do
          use Boundary, deps: [ScratchCore]
        end
        """,
        "lib/scratch_web/page.ex" => """
        defmodule ScratchWeb.Page do
          def total, do: ScratchCore.Ledger.balance()
        end
        """
      }
    )
  end

  defp compile(dir, root) do
    System.cmd("mix", ["compile", "--warnings-as-errors"],
      cd: dir,
      env: ChildEnv.env([{"MIX_ENV", "test"}, {"MIX_DEPS_PATH", Path.join(root, "deps")}]),
      stderr_to_stdout: true
    )
  end

  @tag subject: "platform/FR-144/S1"
  test "a web kit naming an internal kernel module fails to compile, naming both",
       %{tmp_dir: root} do
    web = packages(root, :internal)

    {output, status} = compile(web, root)

    assert status != 0, output
    assert output =~ "forbidden reference to ScratchCore.Ledger"

    assert output =~
             "(module ScratchCore.Ledger is not exported by its owner boundary ScratchCore)"

    assert output =~ "lib/scratch_web/page.ex"
  end

  @tag subject: "platform/FR-144/S2"
  test "tagging the kernel module public is the only edit that publishes it",
       %{tmp_dir: root} do
    web = packages(root, :internal)
    {_, status} = compile(web, root)
    assert status != 0

    File.write!(Path.join(root, "scratch_core/lib/scratch_core/ledger.ex"), ledger(:public))

    {output, status} = compile(web, root)

    assert status == 0, output
    refute output =~ "forbidden reference"
  end

  @tag subject: "Lagrange.Boundary/skips-modules-of-a-missing-dependency"
  test "a public module compiled only beside a missing dependency is not exported",
       %{tmp_dir: root} do
    web = packages(root, :public)

    {output, status} = compile(web, root)

    assert status == 0, output
    refute output =~ "ScratchCore.Optional"
  end
end
