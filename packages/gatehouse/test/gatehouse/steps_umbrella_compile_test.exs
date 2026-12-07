defmodule Gatehouse.StepsUmbrellaCompileTest do
  @moduledoc "`testing/FR-1400`: an umbrella's `compile` runs as a child process."
  use ExUnit.Case, async: false

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @tag subject: "Gatehouse.Steps/an umbrella's compile runs per child"
  test "compile counts as a task Mix runs per umbrella child, only in an umbrella" do
    assert Gatehouse.Steps.recursive?("compile", apps_path: "apps")
    refute Gatehouse.Steps.recursive?("compile", [])
  end

  @tag scenario: "testing/FR-1400/S2"
  test "after the compile step, a later step's compile in the gate's VM enters no umbrella child",
       %{tmp_dir: dir} do
    root = umbrella!(dir)
    Gatehouse.Config.put_scoped(:root, root)

    Mix.Project.in_project(:gatehouse_fr1400_umbrella, root, fn _ ->
      Gatehouse.Steps.task("compile").([])
      assert Code.ensure_loaded?(GatehouseFr1400Child)

      here = File.cwd!()
      assert Mix.Task.run("compile") == :noop
      assert Mix.Task.run("compile.all") == :noop
      assert File.cwd!() == here
    end)
  end

  @tag scenario: "testing/FR-1400/S2"
  test "after the compile step, the gate's VM loads a child's module from the child, not from an app the build no longer belongs to",
       %{tmp_dir: dir} do
    root = umbrella!(dir)
    Gatehouse.Config.put_scoped(:root, root)

    Mix.Project.in_project(:gatehouse_fr1400_umbrella, root, fn _ ->
      stale = Path.join(Mix.Project.build_path(), "lib/gatehouse_fr1400_retired/ebin")
      File.mkdir_p!(stale)

      [{module, beam}] =
        Code.compile_string("defmodule GatehouseFr1400Child do\n def stale?, do: true\nend\n")

      :code.purge(module)
      :code.delete(module)
      File.write!(Path.join(stale, "#{module}.beam"), beam)

      Gatehouse.Steps.task("compile").([])

      refute to_charlist(stale) in :code.get_path()
      assert Code.ensure_loaded?(GatehouseFr1400Child)
      refute function_exported?(GatehouseFr1400Child, :stale?, 0)
    end)
  end

  defp umbrella!(dir) do
    root = Path.join(dir, "umbrella")
    child = Path.join(root, "apps/gatehouse_fr1400_child")
    File.mkdir_p!(Path.join(child, "lib"))

    File.write!(Path.join(root, "mix.exs"), """
    defmodule GatehouseFr1400Umbrella.MixProject do
      use Mix.Project
      def project, do: [apps_path: "apps", version: "0.1.0", deps: []]
    end
    """)

    File.write!(Path.join(child, "mix.exs"), """
    defmodule GatehouseFr1400Child.MixProject do
      use Mix.Project

      def project,
        do: [
          app: :gatehouse_fr1400_child,
          version: "0.1.0",
          build_path: "../../_build",
          deps_path: "../../deps",
          lockfile: "../../mix.lock",
          deps: []
        ]
    end
    """)

    File.write!(Path.join(child, "lib/child.ex"), "defmodule GatehouseFr1400Child do\nend\n")
    root
  end
end
