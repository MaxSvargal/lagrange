defmodule Mix.Tasks.LagrangeGen.InstallTest do
  use ExUnit.Case, async: true

  import Igniter.Test

  defp install(igniter), do: Igniter.compose_task(igniter, "lagrange_gen.install", [])

  test "a bare product gets the usage rules, the agent files and the setup steps" do
    test_project()
    |> install()
    |> assert_creates("AGENTS.md")
    |> tap(fn igniter ->
      agents = igniter.rewrite |> Rewrite.source!("AGENTS.md") |> Rewrite.Source.get(:content)
      assert agents =~ "## The probe"

      for check <-
            ~w(navigation link empty form submit blank other_visitor toggle delete tried expected),
          do: assert(agents =~ "`#{check}`", "AGENTS.md does not explain #{check}")
    end)
    |> assert_creates("CLAUDE.md", "@AGENTS.md\n")
    |> assert_has_patch("mix.exs", """
    + |      {:usage_rules, "~> 1.0", only: [:dev]}
    """)
    |> assert_has_task("usage_rules.sync", [])
    |> assert_creates(".gatehouse.exs")
    |> assert_has_patch(".gitignore", """
    + |/openspec/schemas
    """)
    |> then(fn igniter ->
      mix = igniter.rewrite |> Rewrite.source!("mix.exs") |> Rewrite.Source.get(:content)
      assert mix =~ ~s(package_skills: [:gatehouse_openspec])
      assert mix =~ ~s("lagrange-framework")
      refute mix =~ ~s("phoenix-framework")
      refute mix =~ ~s("ash-framework")
      assert mix =~ ~s(setup: ["deps.get", "lagrange.setup"])
      assert mix =~ ~s(precommit: ["gatehouse.run precommit"])
      assert mix =~ ~s(prepush: ["gatehouse.run prepush"])
      assert mix =~ ~s("openspec.check": ["gatehouse.openspec.check"])

      assert mix =~
               ~s(preferred_envs: [precommit: :test, prepush: :test, "openspec.check": :test])

      assert mix =~
               ~r/\{:gatehouse, "~> 0.1",\s+path:\s+"[^"]*gatehouse",\s+only: \[:dev, :test\],\s+runtime: false\}/

      assert mix =~
               ~r/\{:gatehouse_openspec, "~> 0.1",\s+path:\s+"[^"]*gatehouse_openspec",\s+only: \[:dev, :test\],\s+runtime: false\}/
    end)
  end

  @tag scenario: "deployment/FR-440/S1"
  test "a product gets the loop package beside the gates, so a loop host can run its setup" do
    test_project()
    |> install()
    |> then(fn igniter ->
      mix = igniter.rewrite |> Rewrite.source!("mix.exs") |> Rewrite.Source.get(:content)

      assert mix =~
               ~r/\{:lagrange_loop, "~> 0.1",\s+path:\s+"[^"]*lagrange_loop",\s+only: \[:dev, :test\],\s+runtime: false\}/
    end)
  end

  @tag scenario: "verification/FR-990/S5"
  test "the default gates hold the skills to their usage rules" do
    igniter = install(test_project())

    {gates, _} =
      igniter.rewrite
      |> Rewrite.source!(".gatehouse.exs")
      |> Rewrite.Source.get(:content)
      |> Code.eval_string()

    for gate <- [:precommit, :prepush] do
      assert :usage_rules in gates[:gates][gate]
      assert {:"encapsulated libraries", LagrangeGen.Encapsulated.Check} in gates[:gates][gate]
    end

    assert List.last(gates[:gates][:prepush]) == :"test.affected"
  end

  @tag subject: "Mix.Tasks.LagrangeGen.Install/gates-restated-deps"
  test "the default gates hold the product to the deps Lagrange declares" do
    igniter = install(test_project())

    {gates, _} =
      igniter.rewrite
      |> Rewrite.source!(".gatehouse.exs")
      |> Rewrite.Source.get(:content)
      |> Code.eval_string()

    for gate <- [:precommit, :prepush],
        do: assert({:"restated deps", LagrangeGen.RestatedDeps.Check} in gates[:gates][gate])
  end

  @tag scenario: "gates/FR-067/S4"
  test "the installed gate config takes the framework's rows as an extension" do
    igniter = install(test_project())

    {config, _} =
      igniter.rewrite
      |> Rewrite.source!(".gatehouse.exs")
      |> Rewrite.Source.get(:content)
      |> Code.eval_string()

    assert LagrangeGen.GateDefaults in config[:extensions]
  end

  test "a product's own gate config is kept" do
    test_project(
      files: %{
        ".gatehouse.exs" => "[gates: [precommit: [:format]]]\n"
      }
    )
    |> install()
    |> assert_unchanged(".gatehouse.exs")
  end

  test "a product that depends on gatehouse already keeps its dependency" do
    test_project()
    |> Igniter.Project.Deps.add_dep({:gatehouse, "~> 0.1", only: :dev})
    |> install()
    |> then(fn igniter ->
      mix = igniter.rewrite |> Rewrite.source!("mix.exs") |> Rewrite.Source.get(:content)
      assert mix =~ ~s({:gatehouse, "~> 0.1", only: :dev})
      refute mix =~ ~s({:gatehouse, path:)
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

  @tag subject: "Mix.Tasks.Lagrange.Install/runs-lagrange-gen-install"
  test "the old name runs lagrange_gen.install and says so" do
    test_project()
    |> Igniter.compose_task("lagrange.install", [])
    |> assert_creates("AGENTS.md")
    |> assert_has_notice(&(&1 =~ "mix lagrange_gen.install"))
  end
end
