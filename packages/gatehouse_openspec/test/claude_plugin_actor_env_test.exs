defmodule Gatehouse.OpenSpec.ClaudePluginActorEnvTest do
  @moduledoc """
  The Bash hook marks a subagent's commands with the agent actor and
  leaves the main session's alone, and never fails a command
  (`verification/FR-1162`, `verification/FR-1163`).
  """
  use ExUnit.Case, async: true

  # protects: verification/FR-1162, verification/FR-1163

  @script Path.expand("../priv/claude_plugin/scripts/actor-env.sh", __DIR__)
  @prefix "export GATEHOUSE_ACTOR=agent; "

  defp hook(stdin) do
    System.cmd("bash", ["-c", ~s(printf '%s' "$1" | "$0"), @script, stdin],
      stderr_to_stdout: true
    )
  end

  defp input(fields),
    do:
      JSON.encode!(
        %{tool_name: "Bash", tool_input: fields[:tool_input]}
        |> Map.merge(Map.new(fields[:extra] || []))
      )

  @tag scenario: "verification/FR-1162/S1"
  test "verification/FR-1162/S1 a subagent's command runs as the agent" do
    stdin = input(tool_input: %{command: "printenv GATEHOUSE_ACTOR"}, extra: [agent_id: "a1"])

    assert {out, 0} = hook(stdin)
    command = JSON.decode!(out)["hookSpecificOutput"]["updatedInput"]["command"]

    assert {"agent\n", 0} =
             System.cmd("bash", ["-c", command], env: [{"GATEHOUSE_ACTOR", nil}])
  end

  @tag scenario: "verification/FR-1162/S2"
  test "verification/FR-1162/S2 the main session is untouched" do
    assert {"", 0} = hook(input(tool_input: %{command: "ls"}))
    assert {"", 0} = hook(input(tool_input: %{command: "ls"}, extra: [agent_id: ""]))
  end

  @tag scenario: "verification/FR-1162/S3"
  test "verification/FR-1162/S3 other fields are kept and no decision is set" do
    stdin =
      input(tool_input: %{command: "ls", description: "list"}, extra: [agent_id: "a1"])

    assert {out, 0} = hook(stdin)
    decoded = JSON.decode!(out)["hookSpecificOutput"]
    assert decoded["hookEventName"] == "PreToolUse"
    assert decoded["updatedInput"] == %{"command" => @prefix <> "ls", "description" => "list"}
    refute Map.has_key?(decoded, "permissionDecision")
  end

  @tag scenario: "verification/FR-1163/S1"
  test "verification/FR-1163/S1 malformed input passes through" do
    assert {"", 0} = hook("not json")
    assert {"", 0} = hook(input(tool_input: %{command: 5}, extra: [agent_id: "a1"]))
  end

  @tag scenario: "verification/FR-1163/S2"
  test "verification/FR-1163/S2 a prefixed command is not prefixed twice" do
    stdin = input(tool_input: %{command: @prefix <> "ls"}, extra: [agent_id: "a1"])
    assert {"", 0} = hook(stdin)
  end
end
