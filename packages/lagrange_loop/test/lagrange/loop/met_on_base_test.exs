defmodule Lagrange.Loop.MetOnBaseTest do
  # protects: coding-loop/FR-10401 a task whose own check already passes on the base,
  # every scenario it names cited by a tracked test, is ticked from that check's
  # output with no coder turn.
  use Lagrange.Loop.Case, async: true

  @id Enum.join(["c", "FR-1", "S1"], "/")
  @line "1.1 Add it `#{@id}`\n  Fault-injection: lib/a.ex -- removed\n  Caught-by: test/a_test.exs -- S1 red\n  Verify: `mix test test/a_test.exs` green."
  @done %{"done" => "a", "fragile" => "nothing", "next" => "nothing"}

  defp change(test),
    do:
      planned("status: approved\n", %{
        tasks: tasks([@line]),
        files: %{"lib/a.ex" => "a\n", "test/a_test.exs" => test}
      })

  defp recorder(test) do
    fn argv, _dir ->
      send(test, {:ran, argv})
      {"1 test, 0 failures", 0}
    end
  end

  @tag scenario: "coding-loop/FR-10401/S1"
  test "a cited scenario whose check passes is ticked with no turn", %{dir: dir} do
    root = repo!(dir, %{"c" => change("@tag scenario: \"#{@id}\"\n")})

    {{:ok, :converged, loop}, script} =
      run_loop(root, ["c"], [], gate_command: recorder(self()))

    assert_received {:ran, ["mix", "test", "test/a_test.exs"]}
    assert ScriptedAgent.requests(script) == []
    branch = "loop/c/#{String.slice(loop.id, 0, 8)}"
    assert git!(root, ["show", "#{branch}:openspec/changes/c/tasks.md"]) =~ "- [x] 1.1"
    assert [%{data: %{"note" => note}}] = events(loop, "closed")
    assert note["output"] =~ "1 test, 0 failures"
  end

  @tag scenario: "coding-loop/FR-10401/S2"
  test "an uncited scenario goes to the coder with no pre-run", %{dir: dir} do
    root = repo!(dir, %{"c" => change("# no scenario here\n")})

    {{:ok, :converged, _loop}, script} =
      run_loop(root, ["c"], [%{write: %{"lib/b.ex" => "b"}, note: @done}],
        gate_command: recorder(self())
      )

    refute_received {:ran, _}
    assert [_] = ScriptedAgent.requests(script)
  end
end
