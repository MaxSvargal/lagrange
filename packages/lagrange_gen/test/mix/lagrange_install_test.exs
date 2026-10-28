defmodule Mix.Tasks.Lagrange.InstallTest do
  use ExUnit.Case, async: true

  import Igniter.Test

  defp install(igniter), do: Igniter.compose_task(igniter, "lagrange.install", [])

  test "a bare product gets the usage rules, the agent files and the setup steps" do
    test_project()
    |> install()
    |> assert_creates("AGENTS.md", "# Agents\n")
    |> assert_creates("CLAUDE.md", "@AGENTS.md\n")
    |> assert_has_patch("mix.exs", """
    + |      {:usage_rules, "~> 1.0", only: [:dev]}
    """)
    |> assert_has_task("usage_rules.sync", [])
    |> then(fn igniter ->
      mix = igniter.rewrite |> Rewrite.source!("mix.exs") |> Rewrite.Source.get(:content)
      assert mix =~ ~s(package_skills: [:gatehouse_openspec])
      assert mix =~ ~s("lagrange-framework")
      refute mix =~ ~s("phoenix-framework")
      refute mix =~ ~s("ash-framework")
      assert mix =~ ~s(setup: ["deps.get", "gatehouse.openspec.schemas", "gatehouse.githooks"])
    end)
  end

  test "a direct Ash dependency gets the Ash skill" do
    test_project()
    |> Igniter.Project.Deps.add_dep({:ash, "~> 3.0"})
    |> install()
    |> then(fn igniter ->
      mix = igniter.rewrite |> Rewrite.source!("mix.exs") |> Rewrite.Source.get(:content)
      assert mix =~ ~s("ash-framework")
    end)
  end

  test "a second run changes nothing" do
    test_project()
    |> install()
    |> apply_igniter!()
    |> install()
    |> assert_unchanged()
  end

  test "a product's own usage rules and agent files are kept" do
    test_project(
      files: %{
        "AGENTS.md" => "# Shop\n",
        "mix.exs" => """
        defmodule Test.MixProject do
          use Mix.Project

          def project do
            [app: :test, version: "0.1.0", usage_rules: [file: "CLAUDE.md"], deps: deps()]
          end

          defp deps do
            []
          end
        end
        """
      }
    )
    |> install()
    |> assert_unchanged("AGENTS.md")
    |> then(fn igniter ->
      mix = igniter.rewrite |> Rewrite.source!("mix.exs") |> Rewrite.Source.get(:content)
      assert mix =~ ~s(usage_rules: [file: "CLAUDE.md"])
      refute mix =~ "package_skills"
    end)
  end
end
