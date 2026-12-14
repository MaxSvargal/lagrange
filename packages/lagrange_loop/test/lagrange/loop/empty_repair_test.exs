# protects: coding-loop/FR-1506 a repair that commits no change is recorded as repair_empty, keeps the round count, and a second in a row parks
defmodule Lagrange.Loop.EmptyRepairTest do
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
      config: "[models: [coder: \"opus\", fallback: \"sonnet\"], repairs: 2]",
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

  @tag scenario: "coding-loop/FR-1506/S1"
  test "an empty repair keeps the round count and a second parks", %{dir: dir} do
    root = fixture(dir)

    {{:ok, :waiting, loop}, script} =
      run_loop(
        root,
        ["c"],
        [%{write: %{"lib/a.ex" => "a"}}, %{}, %{}],
        check: gate(:infinity)
      )

    assert length(ScriptedAgent.requests(script)) == 3
    assert [%{data: %{"round" => 1}}, %{data: %{"round" => 1}}] = events(loop, "repair_empty")
    assert Enum.map(events(loop, "repair"), & &1.data["round"]) == [1, 1]
    assert length(events(loop, "finish_gate")) == 1

    assert [item] = Enum.filter(Lagrange.Loop.Inbox.items(root), &is_nil(&1.closed_at))
    assert item.reason =~ "repair_empty"
  end
end
