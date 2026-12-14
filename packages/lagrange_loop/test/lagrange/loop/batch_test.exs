defmodule Lagrange.Loop.BatchTest do
  # protects: the budget bounds a coder session's batch, and batch_tasks when
  # set; the overlap and affinity tests order the next task; a batch crosses a
  # line's changes at a task boundary, with the repairs inside its session.
  use Lagrange.Loop.Case, async: true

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
        "1.1 Do `fixture-x/FR-001/S1` {tokens: 40000}",
        "1.2 Do `fixture-x/FR-002/S1` {tokens: 40000}",
        "1.3 Do `fixture-x/FR-003/S1` {tokens: 40000}"
      ])

    root = repo!(dir, %{"c" => %{tasks: body, contract: c}})

    steps = for f <- ~w(a b c), do: %{write: %{"lib/#{f}.ex" => f}}
    {{:ok, :converged, loop}, script} = run_loop(root, ["c"], steps)

    assert [_] = Enum.uniq(sessions(script))
    branch = "loop/c/#{String.slice(loop.id, 0, 8)}"

    assert subjects(root, branch) == [
             "C 1.1",
             "C 1.2",
             "C 1.3"
           ]

    assert Enum.all?(events(loop, "closed"), &is_map(&1.data["note"]))
    assert length(events(loop, "closed")) == 3
  end

  @tag scenario: "coding-loop/FR-051/S2"
  test "a task on another app and path joins while the budget admits it", %{dir: dir} do
    c = contract([{"fixture-x/FR-001/S1", "stock"}, {"fixture-x/FR-002/S1", "ledger"}])

    body =
      tasks([
        "1.1 Do `fixture-x/FR-001/S1`",
        "1.2 Do `fixture-x/FR-002/S1` in `packages/ledger/lib/ledger/entry.ex` {tokens: 60000}"
      ])

    root = repo!(dir, %{"c" => %{tasks: body, contract: c}}, config: "[batch_rule: :overlap]")

    {{:ok, :converged, loop}, script} =
      run_loop(root, ["c"], [
        %{write: %{"lib/a.ex" => "a"}, calls: [40_000, 90_000]},
        %{write: %{"lib/b.ex" => "b"}}
      ])

    assert [_] = Enum.uniq(sessions(script))
    assert events(loop, "rotated") == []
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
    assert subjects(root, "loop/c/#{run}") == ["C 1.2"]
    assert subjects(root, "loop/d/#{run}") == ["D 1.1"]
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

  @tag scenario: "coding-loop/FR-051/S6"
  test "the nearer task runs next and the other starts a new session", %{dir: dir} do
    body =
      tasks([
        "1.1 Edit `lib/shop/orders/place.ex` {tokens: 60000}",
        "1.2 Edit `lib/billing/invoice.ex` {tokens: 60000}",
        "1.3 Edit `lib/shop/orders/cancel.ex` {tokens: 60000}"
      ])

    root = repo!(dir, %{"c" => %{tasks: body}}, config: "[session_tokens: 220_000]")

    {{:ok, :converged, loop}, script} =
      run_loop(root, ["c"], [
        %{write: %{"lib/shop/orders/place.ex" => "a"}, calls: [40_000, 100_000]},
        %{write: %{"lib/shop/orders/cancel.ex" => "c"}, calls: [150_000, 170_000]},
        %{write: %{"lib/billing/invoice.ex" => "b"}}
      ])

    [one, two, three] = sessions(script)
    assert one == two
    refute three == two
    assert Enum.map(events(loop, "closed"), & &1.data["task"]) == ["1.1", "1.3", "1.2"]
  end
end
