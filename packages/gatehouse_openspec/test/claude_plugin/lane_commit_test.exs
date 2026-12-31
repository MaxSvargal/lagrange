defmodule Gatehouse.OpenSpec.ClaudePlugin.LaneCommitTest do
  @moduledoc """
  A lane's task commit is not graded (`testing/FR-2063`, `testing/FR-2064`).
  `mix` is a stub that logs each call, prints `main` for the base, and fails
  `readonly` while a path under `locked/` is staged.
  """
  use ExUnit.Case, async: true

  # protects: testing/FR-2063, testing/FR-2064, testing/FR-2170, testing/FR-2171

  alias Gatehouse.Verdicts

  @scripts Path.expand("../../priv/claude_plugin/scripts", __DIR__)
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)
    log = Path.join(dir, "mix.log")

    File.write!(Path.join(bin, "mix"), """
    #!/usr/bin/env bash
    printf '%s|%s %s|%s\\n' "${GATEHOUSE_ACTOR:-unset}" "${MIX_ENV-unset}" "${GATEHOUSE_GATE_ENV_GUESS-unset}" "$*" >> "#{log}"
    case "$*" in
      "gatehouse.base --ref") echo main ;;
      "gatehouse.step readonly,test_integrity")
        if git diff --cached --name-only | grep -q '^locked/'; then
          echo 'readonly: locked/a.txt: held'
          exit 1
        fi ;;
    esac
    exit 0
    """)

    File.chmod!(Path.join(bin, "mix"), 0o755)

    project = Path.join(dir, "project")
    File.mkdir_p!(Path.join(project, "locked"))

    File.write!(
      Path.join(project, ".gatehouse.exs"),
      ~s([base: "main", readonly: ["locked/**"]]\n)
    )

    File.write!(Path.join(project, "mix.exs"), "# fixture\n")
    File.write!(Path.join(project, "locked/a.txt"), "held\n")
    git!(project, ["init", "-q", "-b", "main"])
    git!(project, ["config", "user.name", "t"])
    git!(project, ["config", "user.email", "t@t"])
    git!(project, ["add", "-A"])
    git!(project, ["commit", "-qm", "base", "--no-verify"])
    :ok = Gatehouse.Githooks.install(project)

    {:ok, bin: bin, log: log, project: project}
  end

  defp git!(dir, args) do
    {out, 0} = System.cmd("git", args, cd: dir, stderr_to_stdout: true)
    String.trim(out)
  end

  defp lane!(ctx), do: git!(ctx.project, ["switch", "-q", "-c", "lane/x"])

  defp env(ctx, extra) do
    [
      {"PATH", ctx.bin <> ":" <> System.get_env("PATH")},
      {"TMPDIR", ctx.tmp_dir},
      {"GATEHOUSE_LOOP", nil},
      {"GATEHOUSE_ACTOR", nil},
      {"GATEHOUSE_IN_HOOK", nil}
    ] ++ extra
  end

  defp hook(ctx, script, command) do
    input = Path.join(ctx.tmp_dir, "input-#{System.unique_integer([:positive])}.json")
    File.write!(input, JSON.encode!(%{tool_input: %{command: command}, cwd: ctx.project}))

    System.cmd("bash", ["-c", ~s("$0" < "$1" 2>&1), Path.join(@scripts, script), input],
      env: env(ctx, [])
    )
  end

  # What a session's `git commit` does under the plugin: the front hook, the
  # commit when it passes, the back hook.
  defp session_commit(ctx, file, message) do
    File.write!(Path.join(ctx.project, file), message <> "\n")
    git!(ctx.project, ["add", "-A"])
    command = "git commit -qm #{message}"

    case hook(ctx, "precommit.sh", command) do
      {_, 0} ->
        git!(ctx.project, ["-c", "core.hooksPath=/dev/null", "commit", "-qm", message])
        {_, 0} = hook(ctx, "background-gate.sh", command)
        :ok

      {output, 2} ->
        {:refused, output}
    end
  end

  defp queue(ctx), do: Path.join(Path.dirname(Verdicts.path(ctx.project)), "background")

  defp red_head!(ctx) do
    tree = git!(ctx.project, ["rev-parse", "HEAD^{tree}"])

    :ok =
      Verdicts.record(ctx.project, %{
        commit: git!(ctx.project, ["rev-parse", "HEAD"]),
        tree: tree,
        gate: "precommit",
        status: "failed",
        failed: [%{step: "format", finding: "lib/a.ex: not formatted"}]
      })
  end

  @tag scenario: "testing/FR-2063/S1"
  test "testing/FR-2063/S1 a lane commit starts no gate", ctx do
    lane!(ctx)
    head = git!(ctx.project, ["rev-parse", "HEAD"])

    assert :ok = session_commit(ctx, "a.txt", "a")
    refute git!(ctx.project, ["rev-parse", "HEAD"]) == head
    refute File.exists?(queue(ctx))
  end

  @tag scenario: "testing/FR-2063/S2"
  test "testing/FR-2063/S2 a red parent does not refuse a lane commit", ctx do
    lane!(ctx)
    red_head!(ctx)

    assert :ok = session_commit(ctx, "a.txt", "a")
  end

  @tag scenario: "testing/FR-2063/S3"
  test "testing/FR-2063/S3 a guard still runs on a lane", ctx do
    lane!(ctx)
    head = git!(ctx.project, ["rev-parse", "HEAD"])

    assert {:refused, output} = session_commit(ctx, "locked/a.txt", "edit")
    assert output =~ "locked/a.txt"
    assert output =~ "readonly"
    assert git!(ctx.project, ["rev-parse", "HEAD"]) == head
    assert File.read!(ctx.log) =~ "|gatehouse.step readonly,test_integrity\n"
  end

  @tag scenario: "testing/FR-2063/S4"
  test "testing/FR-2063/S4 the base branch is graded as before", ctx do
    red_head!(ctx)
    red = git!(ctx.project, ["rev-parse", "HEAD"])

    File.write!(Path.join(ctx.project, "a.txt"), "a\n")
    git!(ctx.project, ["add", "-A"])

    assert {output, 0} = hook(ctx, "precommit.sh", "git commit -qm a")
    assert output =~ "Warning: commit #{String.slice(red, 0, 12)} has a red precommit verdict"
    assert output =~ "format: lib/a.ex"
  end

  defp agent_commit(ctx, actor, file \\ "a.txt") do
    File.write!(Path.join(ctx.project, file), "x\n")
    git!(ctx.project, ["add", "-A"])

    System.cmd("git", ["commit", "-q", "-m", "x"],
      cd: ctx.project,
      env: env(ctx, [{"GATEHOUSE_ACTOR", actor}]),
      stderr_to_stdout: true
    )
  end

  defp calls(ctx) do
    case File.read(ctx.log) do
      {:ok, text} ->
        text
        |> String.split("\n", trim: true)
        |> Enum.map(&(&1 |> String.split("|") |> List.last()))

      _ ->
        []
    end
  end

  @tag scenario: "testing/FR-2064/S1"
  test "testing/FR-2064/S1 a subagent's lane commit runs two guards", ctx do
    lane!(ctx)
    head = git!(ctx.project, ["rev-parse", "HEAD"])

    assert {_, 0} = agent_commit(ctx, "agent")
    refute git!(ctx.project, ["rev-parse", "HEAD"]) == head
    assert "gatehouse.step readonly,test_integrity" in calls(ctx)
    refute Enum.any?(calls(ctx), &String.starts_with?(&1, "gatehouse.run"))

    tree = git!(ctx.project, ["rev-parse", "HEAD^{tree}"])
    assert Verdicts.fetch(ctx.project, tree, "precommit") == nil
  end

  @tag scenario: "testing/FR-2064/S2"
  test "testing/FR-2064/S2 a guard refuses a subagent's lane commit", ctx do
    lane!(ctx)
    head = git!(ctx.project, ["rev-parse", "HEAD"])

    assert {output, status} = agent_commit(ctx, "agent", "locked/a.txt")
    assert status != 0
    assert output =~ "readonly"
    assert git!(ctx.project, ["rev-parse", "HEAD"]) == head
  end

  @tag scenario: "testing/FR-2170/S2"
  test "testing/FR-2170/S2 a lane commit starts one guard run", ctx do
    lane!(ctx)

    assert {_, 0} = agent_commit(ctx, "agent")

    assert Enum.filter(calls(ctx), &String.starts_with?(&1, "gatehouse.step")) ==
             ["gatehouse.step readonly,test_integrity"]
  end

  @tag scenario: "testing/FR-2171/S4"
  test "testing/FR-2171/S4 the guards start in the recorded gate environment", ctx do
    lane!(ctx)
    common = git!(ctx.project, ["rev-parse", "--path-format=absolute", "--git-common-dir"])
    File.mkdir_p!(Path.join(common, "gatehouse"))
    File.write!(Path.join([common, "gatehouse", "gate_env"]), "test\n")
    File.write!(Path.join(ctx.project, "a.txt"), "x\n")
    git!(ctx.project, ["add", "-A"])

    assert {_, 0} =
             System.cmd("git", ["commit", "-q", "-m", "x"],
               cd: ctx.project,
               env: env(ctx, [{"GATEHOUSE_ACTOR", "agent"}, {"MIX_ENV", nil}]),
               stderr_to_stdout: true
             )

    assert File.read!(ctx.log) =~ "|test 1|gatehouse.step readonly,test_integrity\n"
  end

  @tag subject: "testing/FR-2171/a-record-with-a-capital-is-ignored"
  test "testing/FR-2171 a record no environment is named by is ignored in any locale", ctx do
    lane!(ctx)
    common = git!(ctx.project, ["rev-parse", "--path-format=absolute", "--git-common-dir"])
    File.mkdir_p!(Path.join(common, "gatehouse"))
    File.write!(Path.join([common, "gatehouse", "gate_env"]), "Test\n")
    File.write!(Path.join(ctx.project, "a.txt"), "x\n")
    git!(ctx.project, ["add", "-A"])

    assert {_, 0} =
             System.cmd("git", ["commit", "-q", "-m", "x"],
               cd: ctx.project,
               env:
                 env(ctx, [
                   {"GATEHOUSE_ACTOR", "agent"},
                   {"MIX_ENV", nil},
                   {"LC_ALL", "en_US.UTF-8"}
                 ]),
               stderr_to_stdout: true
             )

    assert File.read!(ctx.log) =~ "|unset unset|gatehouse.step readonly,test_integrity\n"
  end

  @tag scenario: "testing/FR-2064/S3"
  test "testing/FR-2064/S3 the orchestrator's commit is still the gate", ctx do
    lane!(ctx)

    agent_commit(ctx, "orchestrator")
    assert Enum.any?(calls(ctx), &String.starts_with?(&1, "gatehouse.run precommit --tree"))
  end
end
