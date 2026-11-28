# protects: coding-loop/FR-1507 a finish-gate park and an unpushed landing each open an orchestrator item
defmodule Lagrange.Loop.FinishItemAddresseeTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Inbox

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

  defp open_items(root), do: Enum.filter(Inbox.items(root), &is_nil(&1.closed_at))

  @tag scenario: "coding-loop/FR-1507/S1"
  test "a parked finish gate is the orchestrator's", %{dir: dir} do
    root = fixture(dir)

    {{:ok, :waiting, _loop}, _} =
      run_loop(
        root,
        ["c"],
        [
          %{write: %{"lib/a.ex" => "a"}},
          %{write: %{"lib/f1.ex" => "1"}},
          %{write: %{"lib/f2.ex" => "2"}}
        ],
        check: gate(:infinity)
      )

    assert [item] = open_items(root)
    assert item.addressee == "orchestrator"
    assert item.reason =~ "the finish gate failed"
  end

  @tag scenario: "coding-loop/FR-1507/S2"
  test "an unpushed landing names the merge and the remote", %{dir: dir} do
    root = fixture(dir)

    {{:ok, :converged, loop}, _} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}],
        review: [verdict("pass")],
        check: gate(0)
      )

    assert [%{data: %{"pushed" => false, "merge" => merge}}] = events(loop, "landed")
    assert [item] = open_items(root)
    assert item.addressee == "orchestrator"
    assert item.kind == "unpushed"
    assert item.reason =~ merge
    assert item.reason =~ "origin"
  end
end
