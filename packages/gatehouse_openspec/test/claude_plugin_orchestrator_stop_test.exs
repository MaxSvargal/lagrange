defmodule Gatehouse.OpenSpec.ClaudePluginOrchestratorStopTest do
  @moduledoc """
  The Stop hook keeps an orchestrator session from ending a turn asleep
  (`coding-loop/FR-756`).
  """
  use ExUnit.Case, async: true

  # protects: coding-loop/FR-756 a turn that would end asleep is stopped once.

  @script Path.expand("../priv/claude_plugin/scripts/orchestrator-stop.sh", __DIR__)

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    project = Path.join(dir, "project")
    {_, 0} = System.cmd("git", ["init", "-b", "main", "-q", project])
    common = Path.join([project, ".git", "gatehouse"])
    File.mkdir_p!(common)
    File.write!(Path.join(common, "orchestrator-client-client"), "2026-11-07T10:00:00Z\n")
    {:ok, project: project, common: common}
  end

  defp stop(ctx, session, active \\ false) do
    input =
      JSON.encode!(%{
        hook_event_name: "Stop",
        session_id: session,
        cwd: ctx.project,
        stop_hook_active: active
      })

    System.cmd("bash", ["-c", ~s(printf '%s' "$1" | "$0"), @script, input],
      stderr_to_stdout: true
    )
  end

  defp dead_pid do
    {out, 0} = System.cmd("bash", ["-c", "true & echo $!; wait"])
    String.trim(out)
  end

  @tag scenario: "coding-loop/FR-756/S2"
  test "a turn that would end asleep is stopped once", %{common: common} = ctx do
    count = Path.join(common, "orchestrator-client-client.asleep")

    # A marker naming a dead process counts as no wait.
    File.write!(Path.join(common, "orchestrator-wait-client"), dead_pid() <> "\n")

    assert {out, 0} = stop(ctx, "client")
    assert %{"decision" => "block", "reason" => reason} = JSON.decode!(out)
    assert reason =~ "mix lagrange.loop inbox --for orchestrator --wait"
    assert reason =~ "background"
    refute File.exists?(count)

    assert {"", 0} = stop(ctx, "client", true)
    assert [_] = count |> File.read!() |> String.split("\n", trim: true)
  end

  @tag scenario: "coding-loop/FR-756/S3"
  test "a waiting or foreign session is left alone", %{common: common} = ctx do
    File.write!(Path.join(common, "orchestrator-wait-client"), System.pid() <> "\n")
    assert {"", 0} = stop(ctx, "client")
    assert {"", 0} = stop(ctx, "client", true)
    assert {"", 0} = stop(ctx, "other")
    assert {"", 0} = stop(ctx, "other", true)
    assert Path.wildcard(Path.join(common, "*.asleep")) == []

    assert {"", 0} = System.cmd("bash", ["-c", ~s(printf 'not json' | "$0"), @script])
  end
end
