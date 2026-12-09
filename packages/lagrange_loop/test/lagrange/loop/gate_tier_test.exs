defmodule Lagrange.Loop.GateTierTest do
  # protects: coding-loop/FR-2158 a gate task runs its allowlisted commands with no model turn
  use Lagrange.Loop.Case, async: true

  @task_def %{
    "lib/mix/tasks/openspec.check.ex" => "defmodule Mix.Tasks.Openspec.Check do\nend\n"
  }

  defp change(line),
    do: planned("status: approved\n", %{tasks: tasks([line]), files: @task_def})

  defp recorder(test, red) do
    fn argv, _dir ->
      send(test, {:ran, argv})
      if argv == red, do: {"openspec.check: 2 findings\nFR-9 has no scenario", 1}, else: {"ok", 0}
    end
  end

  defp branch(loop), do: "loop/c/#{String.slice(loop.id, 0, 8)}"

  defp ran do
    receive do
      {:ran, argv} -> [argv | ran()]
    after
      0 -> []
    end
  end

  @line "4.1 Run the gates {tier: gate}\n  Verify: `mix format --check-formatted` and `mix openspec.check` green."

  @tag scenario: "coding-loop/FR-2158/S1"
  test "green gate commands tick the task with no agent turn", %{dir: dir} do
    root = repo!(dir, %{"c" => change(@line)})

    {{:ok, :converged, loop}, script} =
      run_loop(root, ["c"], [], gate_command: recorder(self(), nil))

    assert ran() == [["mix", "format", "--check-formatted"], ["mix", "openspec.check"]]

    assert ScriptedAgent.requests(script) == []
    assert git!(root, ["show", "#{branch(loop)}:openspec/changes/c/tasks.md"]) =~ "- [x] 4.1"

    assert [%{data: turn}] = events(loop, "turn")
    assert {turn["role"], turn["weighted"], turn["tokens"]} == {"runner", 0, 0}

    assert [%{data: %{"note" => note}}] = events(loop, "closed")
    assert note["done"] =~ "`mix format --check-formatted`"
    assert note["done"] =~ "`mix openspec.check`"
  end

  @tag scenario: "coding-loop/FR-2158/S2"
  test "a red gate command goes to a standard turn with the command and its output",
       %{dir: dir} do
    root = repo!(dir, %{"c" => change(@line)})

    {{:ok, :converged, loop}, script} =
      run_loop(root, ["c"], [%{write: %{"lib/fix.ex" => "ok"}}],
        gate_command: recorder(self(), ["mix", "openspec.check"])
      )

    assert [request] = ScriptedAgent.requests(script)
    assert {request.model[:model], request.model[:effort]} == {"sonnet", "medium"}
    assert request.prompt =~ "## Gate command failed"
    assert request.prompt =~ "`mix openspec.check`"
    assert request.prompt =~ "FR-9 has no scenario"

    assert [%{data: %{"tier" => "gate", "command" => "mix openspec.check", "exit" => 1}}] =
             events(loop, "check_failed")

    refute Enum.any?(events(loop, "closed"), &(&1.data["role"] == "runner"))
    assert Enum.count(events(loop, "closed")) == 1
    assert Enum.all?(events(loop, "turn"), &(&1.data["role"] != "runner"))
  end

  @tag scenario: "coding-loop/FR-2158/S3"
  test "a command outside the set runs nothing and goes to a mechanical turn", %{dir: dir} do
    line =
      "4.1 Run the gates {tier: gate}\n  Verify: `mix openspec.check` and `rm -rf _build && mix test` green."

    root = repo!(dir, %{"c" => change(line)})

    {{:ok, :converged, loop}, script} =
      run_loop(root, ["c"], [%{write: %{"lib/fix.ex" => "ok"}}],
        gate_command: recorder(self(), nil)
      )

    assert ran() == []
    assert [%{data: %{"refused" => ["rm -rf _build && mix test"]}}] = events(loop, "gate_text")
    assert [request] = ScriptedAgent.requests(script)
    assert {request.model[:model], request.model[:effort]} == {"haiku", "medium"}
  end
end
