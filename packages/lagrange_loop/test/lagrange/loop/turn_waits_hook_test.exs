# protects: coding-loop/FR-480 and coding-loop/FR-481 the turn-waits hook refuses
# an in-turn gate, a waiting shell and a background job with a one-line
# reason naming the allowed command, and passes the same words as arguments.
defmodule Lagrange.Loop.TurnWaitsHookTest do
  use ExUnit.Case, async: true

  @hook Path.expand("../../../priv/hooks/turn-waits.sh", __DIR__)

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  # Runs the hook on a Bash call's PreToolUse input: {exit status, stderr}.
  defp run(dir, command, input \\ %{}) do
    file = Path.join(dir, "input-#{System.unique_integer([:positive])}.json")

    File.write!(
      file,
      JSON.encode!(%{
        "hook_event_name" => "PreToolUse",
        "tool_name" => "Bash",
        "tool_input" => Map.merge(%{"command" => command}, input)
      })
    )

    err = Path.join(dir, "err-#{System.unique_integer([:positive])}")
    {_, status} = System.cmd("bash", ["-c", ~s("$0" < "$1" 2> "$2"), @hook, file, err])
    {status, File.read!(err)}
  end

  defp refused!(dir, command, rule, input \\ %{}) do
    {status, err} = run(dir, command, input)
    assert status == 2, "#{inspect(command)} ran"
    assert [line] = String.split(err, "\n", trim: true)
    assert String.starts_with?(line, "turn-waits: #{rule} refused. Instead: "), line
    line
  end

  @tag scenario: "coding-loop/FR-480/S2"
  test "the gate in a coder turn is refused with the affected tests and the runner's gate", %{
    tmp_dir: dir
  } do
    line = refused!(dir, "cd /wt && MIX_ENV=test mix precommit", "gate")
    assert line =~ "mix gatehouse.affected --since HEAD"
    assert line =~ "the runner's gate"

    for command <- ["mix prepush", "(cd /wt && mix gatehouse.run precommit)"] do
      refused!(dir, command, "gate")
    end
  end

  @tag scenario: "coding-loop/FR-480/S3"
  test "a single step and the affected tests run", %{tmp_dir: dir} do
    for command <- ["mix gatehouse.step credo", "mix gatehouse.affected --since HEAD"] do
      assert run(dir, command) == {0, ""}
    end
  end

  @tag scenario: "coding-loop/FR-481/S1"
  test "a poll on a file is refused with the foreground run and the heavy wait", %{tmp_dir: dir} do
    line = refused!(dir, "until [ -s /tmp/out.exit ]; do sleep 5; done", "until")
    assert line =~ "in the foreground with an explicit `timeout`"
    assert line =~ "mix gatehouse.heavy wait ID"

    for {command, rule} <- [
          {"sleep 60", "sleep"},
          {"while true; do date; done", "while-true"},
          {"while :; do date; done", "while-true"},
          {"tail -f log/gate.log", "follow"},
          {"tail -n 40 -F log/gate.log", "follow"},
          {"journalctl --user -u loop --follow", "follow"}
        ] do
      refused!(dir, command, rule)
    end
  end

  @tag scenario: "coding-loop/FR-481/S2"
  test "a counted poll is refused", %{tmp_dir: dir} do
    refused!(
      dir,
      ~S[for i in $(seq 1 30); do grep -q "^exit " log && break; sleep 10; done],
      "sleep"
    )
  end

  @tag scenario: "coding-loop/FR-481/S3"
  test "a background job is refused with the foreground run and the runner's gate", %{
    tmp_dir: dir
  } do
    line = refused!(dir, "mix test", "background", %{"run_in_background" => true})
    assert line =~ "in the foreground"
    assert line =~ "the runner's gate"
    assert run(dir, "mix test", %{"run_in_background" => false}) == {0, ""}
  end

  @tag scenario: "coding-loop/FR-481/S4"
  test "the words inside arguments and quotes pass, and so does a while read loop", %{
    tmp_dir: dir
  } do
    for command <- [
          "grep -n sleep lib/a.ex",
          ~s(echo "until done"),
          ~s(git -C /wt log | while read l; do echo "$l"; done),
          "git -C /wt log --follow lib/a.ex",
          "tail -n 40 log/gate.log",
          "rg 'mix precommit' docs"
        ] do
      assert run(dir, command) == {0, ""}, command
    end
  end
end
