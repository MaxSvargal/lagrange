# protects: coding-loop/FR-279 a session's prompt inlines a bounded share of the findings and a prompt over the budget parks blocked
defmodule Lagrange.Loop.PromptBudgetTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Prompt, Worktree}

  @log "/var/log/loop/gate-1.log"

  defp many(n) do
    for i <- 1..n do
      %{
        step: "plan",
        file: "openspec/changes/c/tasks.md",
        line: i,
        message: "task #{i} has no estimate " <> String.duplicate("x", 2_000),
        fix: nil,
        log: @log
      }
    end
  end

  @tag scenario: "coding-loop/FR-279/S1"
  test "a check of 1360 findings opens the repair prompt with a bounded list, the count of the rest and the log",
       %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 Build the lot"])}})
    found = many(1360)

    red = fn dir, _gate, _base, _opts ->
      %{
        passed: false,
        gaming: false,
        findings: found,
        failing: ["plan"],
        log: @log,
        tree: Worktree.snapshot_tree(dir)
      }
    end

    {{:ok, _, _}, script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}, %{}], check: red)

    [_turn, first | _] = ScriptedAgent.requests(script)
    listed = Regex.scan(~r/^- openspec\/changes\/c\/tasks\.md:\d+ /m, first.prompt)
    assert length(listed) == Prompt.findings_shown()
    assert first.prompt =~ "and #{1360 - Prompt.findings_shown()} more findings"
    assert first.prompt =~ @log
    assert byte_size(first.prompt) < 40_000

    lines = String.split(Prompt.findings("Open findings", found), "\n", trim: true)
    assert length(lines) == Prompt.findings_shown() + 2
    assert Enum.all?(lines, &(String.length(&1) <= 400))
    assert Prompt.findings("Open findings", Enum.take(found, 3)) =~ ~r/:3 task 3 /
    refute Prompt.findings("Open findings", Enum.take(found, 3)) =~ "more findings"
  end

  test "duplicate findings leave space for the next distinct repair" do
    [first, second] = many(2)
    fixes = List.duplicate(first, Prompt.findings_shown()) ++ [second]

    assert Prompt.findings("Fix", fixes) == Prompt.findings("Fix", [first, second])

    assert Prompt.red_commit("1.1", "a1", fixes) ==
             Prompt.red_commit("1.1", "a1", [first, second])
  end

  @tag scenario: "verification/FR-9169/S3"
  test "repeated locations leave room for another cause and a fix" do
    [sample | _] = many(1)

    repeated =
      for i <- 1..Prompt.findings_shown(), do: %{sample | message: "missing header", line: i}

    other = %{sample | line: 99, fix: "use the declared key"}
    shown = Prompt.findings("Repair", repeated ++ [other])
    assert shown =~ ":1 missing header"
    assert shown =~ ":99 task 1"
    assert shown =~ other.fix
    assert shown =~ @log
    assert shown =~ "1 more findings"
    assert Prompt.red_commit("1.1", "abcd", repeated ++ [other]) =~ ":99 task 1"
  end

  @tag scenario: "coding-loop/FR-279/S2"
  test "a first turn halted over the budget before any tool call parks blocked with the sizes",
       %{dir: dir} do
    root =
      repo!(dir, %{"c" => %{tasks: tasks(["1.1 Build the lot"])}},
        config: "[session_tokens: 220_000, soft_share: 0.8]"
      )

    {{:ok, :waiting, loop}, _} = run_loop(root, ["c"], [%{calls: [{223_872, []}]}])

    assert [%{data: %{"kind" => "hard", "outcome" => "blocked"}}] = events(loop, "overflow")
    [run] = runs(loop)
    assert run.state == :waiting
    assert run.ask =~ ~r/^blocked: task 1\.1: /
    assert run.ask =~ "223872"
    assert run.ask =~ "220000"
    refute run.ask =~ "choose continue"
  end
end
