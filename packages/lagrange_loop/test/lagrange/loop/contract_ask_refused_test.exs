defmodule Lagrange.Loop.ContractAskRefusedTest do
  # protects: coding-loop/FR-808 a change with no contract never asks for a
  # contract approval: the ask goes back to the coder with the reason.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Inbox

  @reason "this change has no contract and no resources; there is nothing to approve"

  defp note(blocked),
    do: %{"done" => "nothing", "fragile" => "nothing", "next" => "wait", "blocked" => blocked}

  defp product_question(text),
    do:
      note(%{"kind" => "product_question", "on" => "c", "evidence" => "tasks.md", "text" => text})

  defp change(meta, contract \\ nil),
    do: %{tasks: tasks(["1.1 One"]), meta: meta, contract: contract}

  @contract "status: approved\nlevel: platform\nversion: 1\nresources: [App.Stock.Item]\n"

  @tag scenario: "coding-loop/FR-808/S1"
  test "a reapproval ask on a contractless change goes back to the coder", %{dir: dir} do
    root = repo!(dir, %{"c" => change("status: approved\nskip_specs: true\n")})
    ask = note("request orchestrator contract reapproval of contract.yaml")

    {{:ok, :converged, loop}, script} =
      run_loop(root, ["c"], [%{note: ask}, %{write: %{"lib/a.ex" => "a"}}])

    [first, second] = ScriptedAgent.requests(script)
    assert second.resume == first.session
    assert second.prompt =~ @reason

    assert [%{data: %{"ask" => recorded, "reason" => @reason}}] = events(loop, "ask_refused")
    assert recorded =~ "contract reapproval"
    assert [%{state: :converged, ask: nil}] = runs(loop)
    assert Inbox.entries(root, []) == []
  end

  @tag scenario: "coding-loop/FR-808/S2"
  test "the same ask on a change with a contract parks as before", %{dir: dir} do
    root = repo!(dir, %{"c" => change("status: approved\n", @contract)})
    ask = product_question("request orchestrator contract reapproval of contract.yaml")

    {{:ok, :waiting, loop}, _script} = run_loop(root, ["c"], [%{note: ask}])

    assert events(loop, "ask_refused") == []
    assert [%{state: :waiting, ask: parked}] = runs(loop)
    assert parked =~ "contract reapproval"
  end

  @tag scenario: "coding-loop/FR-808/S3"
  test "a passing mention of the contract is not refused", %{dir: dir} do
    root = repo!(dir, %{"c" => change("status: approved\nskip_specs: true\n")})
    ask = product_question("task 1.1 missing; the contract scenario names a file I cannot find")

    {{:ok, :waiting, loop}, _script} = run_loop(root, ["c"], [%{note: ask}])

    assert events(loop, "ask_refused") == []
    assert [%{state: :waiting, ask: parked}] = runs(loop)
    assert parked =~ "task 1.1 missing"
  end
end
