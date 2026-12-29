# protects: coding-loop/FR-641 a red finish gate gives agent-owned steps a repair turn and otherwise parks with an ask naming the steps and the log
defmodule Lagrange.Loop.FinishRepairTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Stand.ScriptedAgent

  @req "x/FR-#{300 + 1}"
  @spec_text """
  ## ADDED Requirements

  ### Requirement: `#{@req}` - a level

  The app SHALL keep a level.

  #### Scenario: kept {##{@req}/S1}
  - **WHEN** an item is saved
  - **THEN** its level is kept
  """

  @log "/var/log/gate/prepush.log"

  defp fixture(dir) do
    change =
      planned("status: approved\n", %{
        tasks: tasks(["1.1 Edit `lib/c1.ex` {tokens: 1000}"]),
        spec: @spec_text
      })

    repo!(dir, %{"c" => change},
      config:
        "[models: [coder: \"opus\", fallback: \"sonnet\"], repairs: 2, session_tokens: 220_000, soft_share: 0.8]",
      files: %{"lib/c1.ex" => "ok\n"}
    )
  end

  defp gate(reds) do
    counter = :counters.new(1, [])

    fn wt, gate, _base, _opts ->
      c = check(wt)

      if gate == "prepush" do
        :counters.add(counter, 1, 1)

        if :counters.get(counter, 1) <= reds do
          red = %{
            step: "lint.comments",
            file: "lib/c1.ex",
            line: 1,
            message: "a narrative comment",
            fix: "delete the comment",
            owner: :agent
          }

          Map.merge(c, %{findings: [red], passed: false, failing: ["lint.comments"], log: @log})
        else
          Map.put(c, :log, @log)
        end
      else
        c
      end
    end
  end

  defp kinds(loop),
    do:
      loop
      |> events()
      |> Enum.map(& &1.kind)
      |> Enum.filter(&(&1 in ["repair", "finish_gate"]))

  @tag scenario: "coding-loop/FR-641/S1"
  test "an agent-owned red gets a repair turn", %{dir: dir} do
    root = fixture(dir)

    {{:ok, _outcome, loop}, script} =
      run_loop(
        root,
        ["c"],
        [%{write: %{"lib/a.ex" => "a"}}, %{write: %{"lib/fixed.ex" => "fixed"}}],
        review: [verdict("pass")],
        check: gate(1)
      )

    assert ["finish_gate", "repair", "finish_gate" | _] = kinds(loop)
    assert [_, %{data: %{"passed" => true}} | _] = events(loop, "finish_gate")
    assert [_, repair] = ScriptedAgent.requests(script)
    assert repair.prompt =~ "lint.comments" or repair.prompt =~ "a narrative comment"
    assert repair.prompt =~ "delete the comment"
  end

  # guards: coding-loop/FR-641 a repair turn that overflows with a stable part and
  # crashes the loop, as its task has no line in tasks.md.
  test "a repair turn that overflows waits with its work kept", %{dir: dir} do
    root = fixture(dir)

    partial = %{
      "partial" => true,
      "done" => "half the repair",
      "not_done" => "the other half",
      "learned" => "nothing",
      "fragile" => "nothing",
      "next" => "write the rest",
      "stable_files" => ["lib/fixed.ex"],
      "rest_tokens" => 300_000
    }

    {{:ok, :waiting, loop}, _script} =
      run_loop(
        root,
        ["c"],
        [
          %{write: %{"lib/a.ex" => "a"}},
          %{
            write: %{"lib/fixed.ex" => "RED"},
            calls: [100_000, 180_000, 181_000],
            soft_note: partial
          }
        ],
        review: [verdict("pass")],
        check: gate(1)
      )

    assert [%{data: %{"task" => "finish-gate-1", "stable" => nil, "ref" => ref}}] =
             events(loop, "overflow")

    assert git!(root, ["show", "#{ref}:lib/fixed.ex"]) == "RED"
  end

  @tag scenario: "coding-loop/FR-641/S2"
  test "spent repairs park with an ask", %{dir: dir} do
    root = fixture(dir)

    {{:ok, :waiting, loop}, script} =
      run_loop(
        root,
        ["c"],
        [
          %{write: %{"lib/a.ex" => "a"}},
          %{write: %{"lib/f1.ex" => "1"}},
          %{write: %{"lib/f2.ex" => "2"}},
          %{write: %{"lib/f3.ex" => "3"}}
        ],
        check: gate(:infinity)
      )

    assert length(ScriptedAgent.requests(script)) == 3
    assert length(events(loop, "repair")) == 2
    assert length(events(loop, "finish_gate")) == 3

    assert [item] = Enum.filter(Lagrange.Loop.Inbox.items(root), &is_nil(&1.closed_at))
    assert item.change == "c"
    assert item.reason =~ "lint.comments"
    assert item.reason =~ @log
  end
end
