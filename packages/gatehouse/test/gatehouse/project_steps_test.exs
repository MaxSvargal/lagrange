defmodule Gatehouse.ProjectStepsTest do
  use ExUnit.Case, async: true

  alias Gatehouse.{AshCodegen, Gates, Sobelow, SourceRules}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defmodule Rules do
    @behaviour Gatehouse.SourceRules
    import Gatehouse.SourceRules

    def rules, do: [forbids("no_halt", "**/*.ex", text("halt_now("), "use a message")]
  end

  defp put(dir, rel, body) do
    path = Path.join(dir, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp config(dir, section), do: put(dir, ".gatehouse.exs", section)

  defp info(fun) do
    fun.()
    assert_received {:mix_shell, :info, [line]}
    line
  end

  test "a keyword gate names the three steps" do
    gates = [precommit: [:ash_codegen, :sobelow, :source_rules]]
    [codegen, sobelow, rules, _dead_paths] = Gates.steps(:precommit, gates: gates)

    assert {codegen.name, codegen.scope, codegen.needs} ==
             {"ash_codegen", "ash_codegen", ["compile"]}

    assert {sobelow.name, sobelow.guards} == {"sobelow", :security}
    assert {rules.name, rules.guards, rules.needs} == {"source_rules", :security, ["compile"]}
  end

  @tag scenario: "deployment/FR-9364/S2"
  test "source_rules needs the compile where the project holds rule modules", %{tmp_dir: dir} do
    config(dir, "[gates: [preset: :product]]")
    assert SourceRules.built?(dir)
    config(dir, "[source_rules: [modules: [A.Rules]]]")
    refute SourceRules.built?(dir)
    config(dir, "[gates: [preset: :product]]")
    put(dir, "mix.exs", "def application, do: [env: [gatehouse_source_rules: [A.Rules]]]")
    refute SourceRules.built?(dir)
  end

  describe "ash_codegen" do
    test "takes an app or a list and leaves a domain two projects name to neither", %{
      tmp_dir: dir
    } do
      config(dir, """
      [ash_codegen: [projects: [
        {"apps/shop", [:gatehouse_shop, :gatehouse_shop_extra]},
        {"apps/mail", :gatehouse_mail}
      ]]]
      """)

      assert AshCodegen.projects(dir) == [
               {"apps/shop", [:gatehouse_shop, :gatehouse_shop_extra]},
               {"apps/mail", [:gatehouse_mail]}
             ]

      assert AshCodegen.args("apps/shop", dir) == [
               "--check",
               "--domains",
               "Shop.Orders,Shop.Extra",
               "--snapshot-path",
               Path.join(dir, "apps/shop/priv/resource_snapshots"),
               "--migration-path",
               Path.join(dir, "apps/shop/priv/repo/migrations")
             ]

      assert ["--check", "--domains", "Mail.Sent" | _] = AshCodegen.args("apps/mail", dir)

      assert AshCodegen.domains(dir) ==
               [Shop.Orders, Shop.Shared, Shop.Extra, Mail.Sent]
    end

    test "with no section there is nothing to check", %{tmp_dir: dir} do
      assert AshCodegen.projects(dir) == []
      assert AshCodegen.domains(dir) == []
      assert AshCodegen.run([], dir) == :ok
    end

    test "a project the check cannot read reports as pending, naming it", %{tmp_dir: dir} do
      config(dir, "[]")

      assert AshCodegen.run(["apps/gone"], dir) ==
               {:error, "pending code generation in apps/gone"}

      assert_received {:mix_shell, :error, [message]}
      assert message =~ "no match"
    end
  end

  describe "sobelow" do
    defp project(dir, app, status) do
      put(dir, "apps/#{app}/mix.exs", "")

      put(dir, "mix.exs", """
      defmodule Mix.Tasks.Sobelow do
        use Mix.Task

        def run(args) do
          root = args |> Enum.drop_while(&(&1 != "--root")) |> Enum.at(1)
          File.write!(Path.join(root, "args"), Enum.join(args, " "))
          out = args |> Enum.drop_while(&(&1 != "--out")) |> Enum.at(1)
          File.write!(out, ~s({"findings": {}}))
          IO.puts("scanned " <> root)
          if #{status} != 0 and File.exists?(Path.join(root, "bad")), do: System.halt(#{status})
        end
      end

      defmodule Fixture.MixProject do
        use Mix.Project
        def project, do: [app: :fixture, version: "0.1.0"]
      end
      """)
    end

    test "scans each Mix project under the globs with its arguments", %{tmp_dir: dir} do
      project(dir, "shop", 0)
      project(dir, "mail", 0)
      File.mkdir_p!(Path.join(dir, "apps/not_a_project"))
      config(dir, ~s([sobelow: [projects: ["apps/*", "apps/shop"]]]))

      assert Sobelow.run(["--private"], dir) == :ok
      assert_received {:mix_shell, :info, ["sobelow: 2 projects clean"]}

      args = File.read!(Path.join(dir, "apps/shop/args"))
      assert args =~ ~r/^--format json --out \S+ /

      assert args =~ " --root #{Path.join(dir, "apps/shop")} --threshold medium --private"

      refute File.exists?(Path.join(dir, "apps/not_a_project/args"))
    end

    test "a failing scan raises with the project and its report", %{tmp_dir: dir} do
      project(dir, "shop", 3)
      project(dir, "mail", 3)
      put(dir, "apps/shop/bad", "")
      config(dir, ~s([sobelow: [projects: "apps/*"]]))

      error = assert_raise Mix.Error, fn -> Sobelow.run([], dir) end

      assert error.message =~ "apps/shop:\n"
      assert error.message =~ "scanned " <> Path.join(dir, "apps/shop")
      refute error.message =~ "apps/mail:"
    end

    test "with no section there is nothing to scan", %{tmp_dir: dir} do
      assert Sobelow.run([], dir) == :ok
      assert_received {:mix_shell, :info, ["sobelow: 0 projects clean"]}
    end
  end

  describe "source_rules" do
    test "with no section no rule runs", %{tmp_dir: dir} do
      put(dir, "lib/a.ex", "halt_now(1)\n")
      assert info(fn -> assert SourceRules.run(dir) == :ok end) =~ "0 rules hold"
    end

    test "a section without modules runs no rule", %{tmp_dir: dir} do
      config(dir, ~s([source_rules: [seams: "ops/seams.exs"]]))
      put(dir, "lib/a.ex", "halt_now(1)\n")
      assert info(fn -> assert SourceRules.run(dir) == :ok end) =~ "0 rules hold"
    end

    test "runs the named modules and raises on a finding, past the excluded paths", %{
      tmp_dir: dir
    } do
      config(dir, """
      [source_rules: [modules: [#{inspect(Rules)}], exclude: [~r{^lib/kit/}]]]
      """)

      put(dir, "lib/kit/b.ex", "halt_now(1)\n")
      assert info(fn -> assert SourceRules.run(dir) == :ok end) =~ "1 rules hold"

      put(dir, "lib/a.ex", "halt_now(1)\n")
      error = assert_raise Mix.Error, fn -> SourceRules.run(dir) end
      assert error.message =~ "lib/a.ex:1: no_halt: use a message"
      refute error.message =~ "lib/kit/b.ex"
    end

    test "a named module that does not load raises naming it", %{tmp_dir: dir} do
      config(dir, "[source_rules: [modules: [Shop.NoSuchRules]]]")
      assert_raise ArgumentError, ~r/Shop\.NoSuchRules/, fn -> SourceRules.run(dir) end
    end
  end
end
