# protects: coding-loop/FR-2048, a turn cut while its subagent works ran: it keeps its session and is no empty turn
defmodule Lagrange.Loop.Agent.CutTurnTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Agent.Cli

  @session "a5140f28-0000-4000-8000-000000000001"

  defp cut!(dir) do
    path = Path.join(dir, "cut-cli")

    File.write!(path, """
    #!/bin/sh
    cat > /dev/null
    echo '{"type":"system","subtype":"init","session_id":"#{@session}","model":"m"}'
    echo '{"type":"tool_progress","elapsed_time_seconds":630,"heartbeat":true,"parent_tool_use_id":"toolu_1","session_id":"#{@session}","tool_name":"Bash"}'
    exit 143
    """)

    File.chmod!(path, 0o755)
    path
  end

  defp request(cwd),
    do: %{
      prompt: "p",
      system: "s",
      settings: "{}",
      cwd: cwd,
      model: [model: "haiku"],
      resume: nil,
      schema: %{},
      env: [],
      on_call: fn _, _ -> :cont end
    }

  test "a turn cut after its subagent's heartbeat keeps its session", %{dir: dir} do
    assert {:ok, %{session_id: @session, note: nil}} =
             Cli.turn(request(dir), executable: cut!(dir), silent_ms: nil)
  end
end
