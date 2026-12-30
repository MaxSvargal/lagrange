defmodule Gatehouse.GatesGateEnvGuessTest do
  @moduledoc "The gate environment a rerun records, and a guessed start checked against `cli/0` (`testing/FR-2171`)."
  # protects: testing/FR-2171
  use ExUnit.Case, async: false

  import Gatehouse.GitFixture

  alias Gatehouse.{Config, Gates}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defmodule Prod do
    def project, do: [app: :gate_env_guess_prod, version: "0.1.0"]
    def cli, do: [preferred_envs: [precommit: :prod]]
  end

  defmodule Current do
    def project, do: [app: :gate_env_guess_current, version: "0.1.0"]
    def cli, do: [preferred_envs: [precommit: Mix.env()]]
  end

  defmodule Undeclared do
    def project, do: [app: :gate_env_guess_undeclared, version: "0.1.0"]
  end

  setup %{tmp_dir: dir} do
    repo = Path.join(dir, "repo")
    File.mkdir_p!(repo)
    repo!(repo, %{".gatehouse.exs" => "[]\n"})

    bin = Path.join(dir, "bin")
    log = Path.join(dir, "mix.log")

    put!(
      bin,
      "mix",
      "#!/bin/sh\nprintf 'MIX_ENV=%s GUESS=%s %s\\n' \"${MIX_ENV-unset}\" \"${GATEHOUSE_GATE_ENV_GUESS-unset}\" \"$*\" >> '#{log}'\n"
    )

    File.chmod!(Path.join(bin, "mix"), 0o755)

    path = System.get_env("PATH")
    System.put_env("PATH", bin <> ":" <> path)
    Config.put_scoped(:root, repo)

    on_exit(fn ->
      System.put_env("PATH", path)
      System.delete_env("GATEHOUSE_GATE_ENV_GUESS")
      System.delete_env("GATEHOUSE_GATE_ENV_RERUN")
    end)

    {:ok, repo: repo, log: log, record: Path.join([repo, ".git", "gatehouse", "gate_env"])}
  end

  defp run(project, guess) do
    if guess, do: System.put_env("GATEHOUSE_GATE_ENV_GUESS", "1")
    Mix.Project.push(project, "#{inspect(project)}/mix.exs")

    try do
      ExUnit.CaptureIO.capture_io(fn ->
        Gates.in_gate_env("gatehouse.step", ["readonly,test_integrity"], fn ->
          send(self(), :ran_here)
        end)
      end)
    after
      Mix.Project.pop()
    end
  end

  defp calls(log), do: if(File.exists?(log), do: File.read!(log), else: "")

  @tag scenario: "testing/FR-2171/S1"
  test "testing/FR-2171/S1 a rerun records its environment", ctx do
    run(Prod, false)

    refute_received :ran_here
    assert calls(ctx.log) == "MIX_ENV=prod GUESS=unset gatehouse.step readonly,test_integrity\n"
    assert File.read!(ctx.record) == "prod\n"
  end

  @tag scenario: "testing/FR-2171/S2"
  test "testing/FR-2171/S2 a guess cli/0 declares runs in place", ctx do
    run(Current, true)

    assert_received :ran_here
    assert calls(ctx.log) == ""
    assert System.get_env("GATEHOUSE_GATE_ENV_GUESS") == nil
  end

  @tag scenario: "testing/FR-2171/S3"
  test "testing/FR-2171/S3 a guess cli/0 does not declare reruns in the environment by name",
       ctx do
    File.mkdir_p!(Path.dirname(ctx.record))
    File.write!(ctx.record, "test\n")

    run(Undeclared, true)

    refute_received :ran_here
    assert calls(ctx.log) == "MIX_ENV=unset GUESS=unset gatehouse.step readonly,test_integrity\n"
    refute File.exists?(ctx.record)
  end

  test "a rerun that got another environment runs in place, once, and says so", ctx do
    System.put_env("GATEHOUSE_GATE_ENV_RERUN", "1")

    assert ExUnit.CaptureIO.capture_io(:stderr, fn -> run(Prod, false) end) =~
             "the rerun got MIX_ENV=test, not prod"

    assert_received :ran_here
    assert calls(ctx.log) == ""
    assert System.get_env("GATEHOUSE_GATE_ENV_RERUN") == nil
  end

  test "a rerun is marked as one", ctx do
    mix = ctx.log |> Path.dirname() |> Path.join("bin/mix")
    File.write!(mix, "#!/bin/sh\necho \"RERUN=$GATEHOUSE_GATE_ENV_RERUN\" >> '#{ctx.log}'\n")

    run(Prod, false)

    assert calls(ctx.log) == "RERUN=1\n"
  end

  test "a wrong declared guess reruns in the declared environment", ctx do
    run(Prod, true)

    refute_received :ran_here
    assert calls(ctx.log) == "MIX_ENV=prod GUESS=unset gatehouse.step readonly,test_integrity\n"
  end
end
