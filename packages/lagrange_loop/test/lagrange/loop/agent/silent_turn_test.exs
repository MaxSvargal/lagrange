defmodule Lagrange.Loop.Agent.SilentTurnTest do
  # guards: an agent CLI turn that writes no line for `loop: [silent_minutes:]`
  # is stopped and ends as a harness fault, while one that keeps writing runs on
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Agent.Cli

  @deadline 2_000

  defp script!(dir, name, body) do
    path = Path.join(dir, name)
    File.write!(path, "#!/bin/sh\ncat > /dev/null\n" <> body)
    File.chmod!(path, 0o755)
    path
  end

  defp silent!(dir),
    do:
      script!(dir, "silent-cli", """
      echo "{\\"type\\":\\"system\\",\\"session_id\\":\\"s1\\",\\"pid\\":$$}"
      exec sleep 30
      """)

  defp chatty!(dir),
    do:
      script!(dir, "chatty-cli", """
      for n in $(seq 15); do
        echo '{"type":"system","session_id":"s1"}'
        sleep 0.2
      done
      echo '{"type":"result","session_id":"s1","result":"done","structured_output":{"done":"x","fragile":"y","next":"z"}}'
      """)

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

  defp alive?(pid),
    do: match?({_, 0}, System.cmd("kill", ["-0", to_string(pid)], stderr_to_stdout: true))

  test "a turn silent past its deadline is stopped and ends as a harness fault", %{dir: dir} do
    test = self()
    on_event = fn event -> send(test, {:event, event}) end
    started = System.monotonic_time(:millisecond)

    assert {:error, {:agent_silent, _deadline, _tail}} =
             Cli.turn(Map.put(request(dir), :on_event, on_event),
               executable: silent!(dir),
               silent_ms: @deadline
             )

    assert System.monotonic_time(:millisecond) - started < 2 * @deadline + 500
    assert_received {:event, %{"pid" => pid}}
    refute alive?(pid)
  end

  test "a turn that writes a line within each deadline is not stopped", %{dir: dir} do
    assert {:ok, %{text: "done"}} =
             Cli.turn(request(dir), executable: chatty!(dir), silent_ms: @deadline)
  end

  test "with no deadline a turn runs as before", %{dir: dir} do
    assert {:ok, %{text: "done"}} =
             Cli.turn(request(dir), executable: chatty!(dir), silent_ms: nil)
  end
end
