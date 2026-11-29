defmodule Gatehouse.RunnersTest do
  use ExUnit.Case, async: true
  # guards: priv/runners

  alias Gatehouse.Steps

  @runners Path.expand("../../priv/runners", __DIR__)
  @package Path.expand("../..", __DIR__)
  @step_alias Path.expand("../../priv/mix/step_alias.exs", __DIR__)

  @env [{"MIX_ENV", "test"}, {"MIX_DEPS_PATH", nil}, {"MIX_BUILD_PATH", nil}]
  @unformatted "defmodule   Broken do\nend\n"

  for file <- ["lefthook.yml", ".check.exs", ".pre-commit-config.yaml"] do
    test "#{file} calls every default step" do
      text = File.read!(Path.join(@runners, unquote(file)))

      for step <- Steps.defaults(:precommit) do
        assert text =~ "mix gatehouse.step #{step}"
      end
    end
  end

  describe "the shipped runner configs" do
    @describetag :scratch_project
    @describetag timeout: 300_000

    test "the shipped format command fails on a defect with its message and fix" do
      dir = project()

      {output, status} = System.shell("mix gatehouse.step format 2>&1", cd: dir, env: @env)

      assert status == 1
      assert output =~ "lib/broken.ex"
      assert output =~ "fix: run `mix format`"
    end

    @tag subject: "Gatehouse.Gates/gate-tasks-rerun-in-the-declared-env"
    test "a step run by name in dev answers in the environment precommit prefers" do
      dir =
        project(
          cli: "def cli, do: [preferred_envs: [precommit: :test]]",
          inputs: ~S|if(Mix.env() == :test, do: ["lib/**/*.ex"], else: [])|
        )

      {output, status} =
        System.cmd("mix", ["gatehouse.step", "format"],
          cd: dir,
          env: List.keyreplace(@env, "MIX_ENV", 0, {"MIX_ENV", "dev"}),
          stderr_to_stdout: true
        )

      assert status == 1, output
      assert output =~ "lib/broken.ex"
    end

    @tag subject: "Gatehouse.Gates/gate-tasks-rerun-in-the-declared-env"
    test "a JSON step rerun over a cold gate build prints one JSON object on stdout" do
      dir =
        project(
          cli: "def cli, do: [preferred_envs: [precommit: :test]]",
          inputs: ~S|if(Mix.env() == :test, do: ["lib/**/*.ex"], else: [])|
        )

      dev = List.keyreplace(@env, "MIX_ENV", 0, {"MIX_ENV", "dev"})
      {_output, 0} = System.cmd("mix", ["compile"], cd: dir, env: dev, stderr_to_stdout: true)
      File.rm_rf!(Path.join(dir, "_build/test"))

      {stdout, status} =
        System.cmd("sh", ["-c", "mix gatehouse.step format --format json 2>/dev/null"],
          cd: dir,
          env: dev
        )

      assert status == 1, stdout
      assert %{"step" => "format", "status" => "blocked"} = JSON.decode!(stdout)
    end

    @tag subject: "Mix.Tasks.Gatehouse.Step/json-step-over-cold-dev-build"
    test "a JSON step over a cold dev build keeps the dependency compile off stdout" do
      dir =
        project(
          preamble: ~s|Code.require_file(#{inspect(@step_alias)})|,
          aliases: "Gatehouse.StepAlias.aliases()"
        )

      {stdout, status} =
        System.cmd("sh", ["-c", "mix gatehouse.step format --format json 2>/dev/null"],
          cd: dir,
          env: @env
        )

      assert status == 1, stdout
      assert %{"step" => "format", "status" => "blocked"} = JSON.decode!(stdout)
    end

    @tag subject: "verification/FR-082/S3"
    @tag :lefthook
    test "lefthook pre-commit fails over a blocking defect" do
      dir = project()
      File.cp!(Path.join(@runners, "lefthook.yml"), Path.join(dir, "lefthook.yml"))

      git(dir, ["init", "-b", "main", "-q"])
      {_, 0} = System.cmd("lefthook", ["install"], cd: dir, stderr_to_stdout: true)
      git(dir, ["add", "-A"])

      {output, status} =
        System.cmd(
          "git",
          ["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-qm", "x"],
          cd: dir,
          env: @env,
          stderr_to_stdout: true
        )

      assert status != 0
      assert output =~ "lib/broken.ex"
      assert output =~ "fix: run `mix format`"
    end
  end

  defp project(opts \\ []) do
    dir = Path.join(System.tmp_dir!(), "gatehouse-runner-#{System.unique_integer([:positive])}")
    on_exit(fn -> File.rm_rf!(dir) end)
    File.mkdir_p!(Path.join(dir, "lib"))
    File.write!(Path.join(dir, "lib/broken.ex"), @unformatted)

    File.write!(
      Path.join(dir, ".formatter.exs"),
      "[inputs: #{opts[:inputs] || ~s(["lib/**/*.ex"])}]\n"
    )

    File.write!(Path.join(dir, ".gitignore"), "_build\ndeps\n")

    File.write!(Path.join(dir, "mix.exs"), """
    #{opts[:preamble]}

    defmodule Scratch.MixProject do
      use Mix.Project

      def project do
        [
          app: :scratch,
          version: "0.1.0",
          elixir: "~> 1.18",
          deps: [{:gatehouse, path: #{inspect(@package)}}],
          aliases: #{opts[:aliases] || "[]"}
        ]
      end

      #{opts[:cli]}
    end
    """)

    {output, status} = System.cmd("mix", ["deps.get"], cd: dir, env: @env, stderr_to_stdout: true)

    assert status == 0, output
    dir
  end

  defp git(dir, args) do
    {output, status} = System.cmd("git", args, cd: dir, stderr_to_stdout: true)
    assert status == 0, output
  end
end
