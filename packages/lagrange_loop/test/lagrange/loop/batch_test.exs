defmodule Lagrange.Loop.BatchTest do
  # protects: tasks whose write sets overlap share one coder session in run
  # order, up to batch_tasks, across a line's changes at a task boundary,
  # with the repairs inside the batch's session.
  use Lagrange.Loop.Case, async: false

  defp contract(rows) do
    "scenarios:\n" <>
      Enum.map_join(rows, "", fn {id, app} ->
        "  - id: #{id}\n    test: test/#{app}_test.exs\n    app: #{app}\n"
      end)
  end

  defp sessions(script), do: Enum.map(ScriptedAgent.requests(script), & &1.session)

  @tag scenario: "coding-loop/FR-051/S1"
  test "three tasks on one app run in one session", %{dir: dir} do
    c =
      contract([
        {"fixture-x/FR-001/S1", "stock"},
        {"fixture-x/FR-002/S1", "stock"},
        {"fixture-x/FR-003/S1", "stock"}
      ])

    body =
      tasks([
        "1.1 Do `fixture-x/FR-001/S1`",
        "1.2 Do `fixture-x/FR-002/S1`",
        "1.3 Do `fixture-x/FR-003/S1`"
      ])

    root = repo!(dir, %{"c" => %{tasks: body, contract: c}}, config: "[batch_tasks: 6]")

    steps = for f <- ~w(a b c), do: %{write: %{"lib/#{f}.ex" => f}}
    {{:ok, :converged, loop}, script} = run_loop(root, ["c"], steps)

    assert [_] = Enum.uniq(sessions(script))
    branch = "loop/c/#{String.slice(loop.id, 0, 8)}"

    assert subjects(root, branch) == [
             "Do `fixture-x/FR-001/S1`",
             "Do `fixture-x/FR-002/S1`",
             "Do `fixture-x/FR-003/S1`"
           ]

    assert Enum.all?(events(loop, "closed"), &is_map(&1.data["note"]))
    assert length(events(loop, "closed")) == 3
  end

  @tag scenario: "coding-loop/FR-051/S2"
  test "a task on another app and path starts a new session", %{dir: dir} do
    c = contract([{"fixture-x/FR-001/S1", "stock"}, {"fixture-x/FR-002/S1", "ledger"}])

    body =
      tasks([
        "1.1 Do `fixture-x/FR-001/S1`",
        "1.2 Do `fixture-x/FR-002/S1` in `packages/ledger/lib/ledger/entry.ex`"
      ])

    # FR-051 is the overlap rule; under :affinity the shared `test` directory
    # of the two contract paths reaches 0.2 (coding-loop/FR-347).
    root = repo!(dir, %{"c" => %{tasks: body, contract: c}}, config: "[batch_rule: :overlap]")

    {{:ok, :converged, loop}, script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}, %{write: %{"lib/b.ex" => "b"}}])

    [one, two] = sessions(script)
    refute one == two
    [rotated] = events(loop, "rotated")
    assert rotated.data["reason"] =~ "write set does not overlap"
  end

  @tag scenario: "coding-loop/FR-051/S3"
  test "batch_tasks caps the session", %{dir: dir} do
    root =
      repo!(dir, %{"c" => %{tasks: tasks(["1.1 One", "1.2 Two", "1.3 Three"])}},
        config: "[batch_tasks: 2]"
      )

    steps = for f <- ~w(a b c), do: %{write: %{"lib/#{f}.ex" => f}}
    {{:ok, :converged, _}, script} = run_loop(root, ["c"], steps)

    [one, two, three] = sessions(script)
    assert one == two
    refute three == two
  end

  @tag scenario: "coding-loop/FR-051/S4"
  test "a line's next change joins the session after the branch switch", %{dir: dir} do
    cbody =
      "## 1. Work\n\n- [x] 1.1 Done\n- [ ] 1.2 Do `fixture-x/FR-001/S1`\n"

    changes = %{
      "c" => %{tasks: cbody, contract: contract([{"fixture-x/FR-001/S1", "stock"}])},
      "d" => %{
        tasks: tasks(["1.1 Do `fixture-x/FR-002/S1`"]),
        contract: contract([{"fixture-x/FR-002/S1", "stock"}])
      }
    }

    root = repo!(dir, changes)

    {{:ok, :converged, loop}, script} =
      run_loop(root, ["c", "d"], [
        %{write: %{"lib/c.ex" => "c"}},
        %{write: %{"lib/d.ex" => "d"}}
      ])

    [first, second] = ScriptedAgent.requests(script)
    assert second.resume == first.session
    run = String.slice(loop.id, 0, 8)
    assert second.prompt =~ "switched to change d, branch `loop/d/#{run}`"
    assert second.prompt =~ "lib/c.ex"
    assert subjects(root, "loop/c/#{run}") == ["Do `fixture-x/FR-001/S1`"]
    assert subjects(root, "loop/d/#{run}") == ["Do `fixture-x/FR-002/S1`"]
    assert Enum.map(events(loop, "finish_gate"), & &1.change) == ["c", "d"]
  end

  @tag scenario: "coding-loop/FR-051/S5"
  test "a repair stays in the batch's session and the next task follows in it", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One", "1.2 Two"])}})

    {{:ok, :converged, _}, script} =
      run_loop(root, ["c"], [
        %{write: %{"lib/a.ex" => "RED"}},
        %{write: %{"lib/a.ex" => "a"}},
        %{write: %{"lib/b.ex" => "b"}}
      ])

    assert [_] = Enum.uniq(sessions(script))
    assert length(sessions(script)) == 3
  end
end
