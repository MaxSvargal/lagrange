defmodule Gatehouse.OpenSpec.ClaudePluginStopTest do
  @moduledoc """
  The plugin's `SubagentStop` hook keeps a subagent from ending its turn
  while a background shell it started still runs (`verification/FR-1104`).
  Each transcript is built here, line by line, in the shape the harness
  writes: a tool result carrying `backgroundTaskId`, a queued
  `<task-notification>` for a finished job, a `TaskStop` call for a
  stopped one.
  """
  use ExUnit.Case, async: true

  # protects: verification/FR-1104

  @package Path.expand("..", __DIR__)
  @hooks Path.join(@package, "priv/claude_plugin/hooks/hooks.json")

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp registered_commands do
    for entry <- JSON.decode!(File.read!(@hooks))["hooks"]["SubagentStop"] || [],
        hook <- entry["hooks"],
        do: hook["command"]
  end

  defp stop(dir, input) do
    file = Path.join(dir, "input.json")
    File.write!(file, JSON.encode!(input))
    [command] = Enum.filter(registered_commands(), &String.contains?(&1, "stop-on-running-job"))

    System.cmd("bash", ["-c", ~s(#{command} < "$0"), file],
      env: [{"CLAUDE_PLUGIN_ROOT", @package}],
      stderr_to_stdout: true
    )
  end

  defp transcript(dir, lines) do
    path = Path.join(dir, "agent.jsonl")
    File.write!(path, Enum.map_join(lines, "", &(JSON.encode!(&1) <> "\n")))
    path
  end

  defp input(transcript, active \\ false) do
    %{
      hook_event_name: "SubagentStop",
      session_id: "s",
      transcript_path: "/nonexistent/session.jsonl",
      agent_transcript_path: transcript,
      stop_hook_active: active
    }
  end

  defp started(tool_use, id) do
    [
      %{
        type: "assistant",
        message: %{
          role: "assistant",
          content: [
            %{
              type: "tool_use",
              id: tool_use,
              name: "Bash",
              input: %{command: "mix test", run_in_background: true}
            }
          ]
        }
      },
      %{
        type: "user",
        message: %{
          role: "user",
          content: [
            %{
              type: "tool_result",
              tool_use_id: tool_use,
              content: "Command running in background with ID: #{id}."
            }
          ]
        },
        toolUseResult: %{stdout: "", stderr: "", interrupted: false, backgroundTaskId: id}
      }
    ]
  end

  defp notified(id, status) do
    %{
      type: "queue-operation",
      operation: "enqueue",
      content:
        "<task-notification>\n<task-id>#{id}</task-id>\n<status>#{status}</status>\n" <>
          "<summary>Background command finished</summary>\n</task-notification>"
    }
  end

  defp task_stop(id) do
    %{
      type: "assistant",
      message: %{
        role: "assistant",
        content: [%{type: "tool_use", id: "toolu_stop", name: "TaskStop", input: %{task_id: id}}]
      }
    }
  end

  defp said(text) do
    %{type: "assistant", message: %{role: "assistant", content: [%{type: "text", text: text}]}}
  end

  defp blocked?({out, 0}), do: match?(%{"decision" => "block"}, JSON.decode(out) |> elem(1))
  defp blocked?(_), do: false

  test "the plugin registers the hook on SubagentStop only" do
    assert registered_commands() ==
             [
               "${CLAUDE_PLUGIN_ROOT}/priv/claude_plugin/scripts/stop-on-running-job.sh",
               "${CLAUDE_PLUGIN_ROOT}/priv/claude_plugin/scripts/agent-run.sh"
             ]

    stop = JSON.decode!(File.read!(@hooks))["hooks"] |> Map.get("Stop", [])

    refute Enum.any?(stop, fn %{"hooks" => hooks} ->
             Enum.any?(hooks, &(&1["command"] =~ "stop-on-running-job"))
           end)
  end

  describe "verification/FR-1104/S1" do
    test "a running job blocks the stop and names the job id", %{tmp_dir: dir} do
      path = transcript(dir, started("toolu_1", "bjob1") ++ [said("Waiting for the tests.")])

      assert {out, 0} = stop(dir, input(path))
      assert %{"decision" => "block", "reason" => reason} = JSON.decode!(out)
      assert reason =~ "bjob1"
      assert reason =~ "Monitor"
      assert reason =~ "TaskStop"
    end

    test "only the jobs still running are named", %{tmp_dir: dir} do
      lines =
        started("toolu_1", "bdone") ++
          started("toolu_2", "brun") ++ [notified("bdone", "completed"), said("Done.")]

      assert {out, 0} = stop(dir, input(transcript(dir, lines)))
      assert %{"decision" => "block", "reason" => reason} = JSON.decode!(out)
      assert reason =~ "brun"
      refute reason =~ "bdone"
    end

    test "a progress notification is not a completion", %{tmp_dir: dir} do
      lines = started("toolu_1", "bjob1") ++ [notified("bjob1", "running")]
      assert blocked?(stop(dir, input(transcript(dir, lines))))
    end
  end

  describe "verification/FR-1104/S2" do
    for status <- ["completed", "failed", "killed"] do
      test "a job whose #{status} notification follows lets the stop through", %{tmp_dir: dir} do
        lines = started("toolu_1", "bjob1") ++ [notified("bjob1", unquote(status)), said("Done.")]

        assert {"", 0} = stop(dir, input(transcript(dir, lines)))
      end
    end

    test "one notification naming two finished jobs lets the stop through", %{tmp_dir: dir} do
      notice = %{
        type: "user",
        message: %{
          role: "user",
          content:
            "<task-notification>\n<task-id>bjob1</task-id>\n<task-id>bjob2</task-id>\n" <>
              "<status>stopped</status>\n</task-notification>"
        }
      }

      lines = started("toolu_1", "bjob1") ++ started("toolu_2", "bjob2") ++ [notice]
      assert {"", 0} = stop(dir, input(transcript(dir, lines)))
    end

    test "a job stopped with TaskStop lets the stop through", %{tmp_dir: dir} do
      lines = started("toolu_1", "bjob1") ++ [task_stop("bjob1")]
      assert {"", 0} = stop(dir, input(transcript(dir, lines)))
    end

    test "a session with no background job lets the stop through", %{tmp_dir: dir} do
      assert {"", 0} = stop(dir, input(transcript(dir, [said("Nothing ran.")])))
    end
  end

  describe "verification/FR-1104/S3" do
    test "with stop_hook_active the hook lets a running job's stop through", %{tmp_dir: dir} do
      path = transcript(dir, started("toolu_1", "bjob1"))

      assert blocked?(stop(dir, input(path)))
      assert {"", 0} = stop(dir, input(path, true))
    end

    test "a transcript that does not exist lets the stop through", %{tmp_dir: dir} do
      assert {"", 0} = stop(dir, input(Path.join(dir, "missing.jsonl")))
    end

    test "a transcript line that is not JSON is skipped", %{tmp_dir: dir} do
      path = transcript(dir, started("toolu_1", "bjob1"))
      File.write!(path, "not json\n", [:append])
      assert blocked?(stop(dir, input(path)))
    end
  end
end
