defmodule Gatehouse.UsageRulesTest do
  @moduledoc "A product's generated skills that lag their usage rules fail its gate (`verification/FR-990`)."
  # Sync: node_global -- a test exports MIX_ENV and MIX_BUILD_PATH, which every subprocess inherits.
  use ExUnit.Case, async: false

  alias Gatehouse.{Gates, Planner, UsageRules}

  @moduletag :tmp_dir

  # The task is in the `dev` code path only, as a dev-only dependency's is.
  @project """
  defmodule Fixture.MixProject do
    use Mix.Project

    def project do
      [
        app: :usage_rules_fixture,
        version: "0.1.0",
        elixirc_paths: if(Mix.env() == :dev, do: ["dev"], else: [])
      ]
    end
  end
  """

  @task """
  defmodule Mix.Tasks.UsageRules.Sync do
    use Mix.Task

    def run(["--check"]) do
      File.write!("ran_in", "\#{Mix.env()} \#{Mix.Project.build_path()}")

      if File.read!("skill.md") != File.read!("rule.md") do
        IO.puts("skill.md would change")
        System.halt(1)
      end
    end
  end
  """

  setup %{tmp_dir: dir} do
    File.write!(Path.join(dir, "mix.exs"), @project)
    File.mkdir_p!(Path.join(dir, "dev"))
    File.write!(Path.join(dir, "dev/sync.ex"), @task)
    File.write!(Path.join(dir, "rule.md"), "rule\n")
    File.write!(Path.join(dir, "skill.md"), "rule\n")
  end

  @tag scenario: "verification/FR-990/S1"
  test "a skill in step with its rule passes", %{tmp_dir: dir} do
    assert UsageRules.check(dir) == :ok
  end

  @tag scenario: "verification/FR-990/S2"
  test "a changed page fails with the sync's output, and the step names the fix", %{tmp_dir: dir} do
    File.write!(Path.join(dir, "skill.md"), "edited by hand\n")

    error = assert_raise Mix.Error, fn -> UsageRules.check(dir) end

    assert error.message =~ "skill.md would change"
    assert error.message =~ "lag their usage rules"
    assert [step] = Gates.steps(:precommit, gates: [precommit: [:usage_rules]])
    assert step.fix == {:run, "mix usage_rules.sync --yes"}
    assert step.command == "usage_rules.sync --check"
    assert step.needs == ["compile"]
  end

  @tag scenario: "verification/FR-990/S3"
  test "a diff that cannot change a skill skips the step" do
    step = Gatehouse.Steps.step(:usage_rules)

    for path <- ["mix.exs", "mix.lock", ".claude/skills/lagrange-framework/SKILL.md"] do
      assert Planner.plan(step, [path], nil) == {:run, []}, path
    end

    assert Planner.plan(step, ["lib/my_app/notes.ex"], nil) == :skip
  end

  @tag scenario: "verification/FR-990/S4"
  test "the check runs in dev under a gate whose shell exports another build", %{tmp_dir: dir} do
    previous = System.get_env()
    System.put_env("MIX_ENV", "test")
    System.put_env("MIX_BUILD_PATH", Path.join(dir, "_build/elsewhere"))

    on_exit(fn ->
      for name <- ~w(MIX_ENV MIX_BUILD_PATH) do
        case previous[name] do
          nil -> System.delete_env(name)
          value -> System.put_env(name, value)
        end
      end
    end)

    assert UsageRules.check(dir) == :ok
    assert File.read!(Path.join(dir, "ran_in")) =~ ~r"^dev .*/_build/dev$"
  end
end
