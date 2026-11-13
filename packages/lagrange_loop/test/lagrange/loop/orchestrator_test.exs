defmodule Lagrange.Loop.OrchestratorTest do
  # protects: coding-loop/FR-196 the orchestrator's notes live in the loop
  # database, and one brief prints the same picture to every client.
  use Lagrange.Loop.Case, async: false

  import ExUnit.CaptureIO

  alias Lagrange.Loop.Orchestrator
  alias Lagrange.Loop.Store.{LedgerEntry, Loop, TaskRun}

  defp fixture(dir) do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    File.cd!(root, fn -> File.cwd!() end)
  end

  defp loop!(root, cmd, args) do
    File.cd!(root, fn -> capture_io(fn -> Mix.Tasks.Lagrange.Loop.run([cmd | args]) end) end)
  end

  defp as(person, fun) do
    LagrangeTestKit.Env.with_env(%{"LAGRANGE_PERSON" => person})
    fun.()
  end

  @tag scenario: "coding-loop/FR-196/S1"
  test "another person's notes are in the brief", %{dir: dir} do
    root = fixture(dir)

    as("ann", fn ->
      loop!(root, "ledger", ["put", "lane", "x", "lane/x from origin/main"])
      loop!(root, "ledger", ["put", "decision", "d1", "x before y: y needs x's table"])
      loop!(root, "ledger", ["put", "plan", "p1", "land x, then ask q2"])
    end)

    out = as("bo", fn -> loop!(root, "brief", ["--orchestrator"]) end)

    assert out =~ "lane x running rev 0 by ann: lane/x from origin/main"
    assert out =~ "decision d1 rev 0 by ann: x before y: y needs x's table"
    assert out =~ "plan p1 open rev 0 by ann: land x, then ask q2"
    assert out =~ ~r/^state-hash: [0-9a-f]{16}$/m
  end

  @tag scenario: "coding-loop/FR-196/S7"
  test "the ledger refuses what is not a pointer, through the command and the store", %{dir: dir} do
    root = fixture(dir)
    long = String.duplicate("a", 281)

    for put <- [
          fn kind, key, text, state ->
            loop!(root, "ledger", ["put", kind, key, text] ++ state)
          end,
          fn kind, key, text, state ->
            opts = if state == [], do: [], else: [state: List.last(state)]

            case Orchestrator.put(root, kind, key, text, opts) do
              {:ok, _} -> :ok
              {:error, reason} -> raise Mix.Error, message: reason
            end
          end
        ] do
      assert_raise Mix.Error, ~r/kind "notes" is not a ledger kind/, fn ->
        put.("notes", "n", "text", [])
      end

      assert_raise Mix.Error, ~r/state "finished" is not a state of lane/, fn ->
        put.("lane", "x", "text", ["--state", "finished"])
      end

      assert_raise Mix.Error, ~r/over the limit of 280/, fn -> put.("plan", "p", long, []) end
      put.("plan", "p", String.duplicate("a", 280), [])
    end

    {:ok, _} = Orchestrator.put(root, "decision", "d", "keep x", person: "ann")

    assert_raise Mix.Error, ~r/decision d is unchangeable/, fn ->
      loop!(root, "ledger", ["put", "decision", "d", "drop x"])
    end

    assert {:error, reason} = Orchestrator.put(root, "decision", "d", "drop x")
    assert reason =~ "decision d is unchangeable"

    assert [%{kind: "decision", text: "keep x", rev: 0}, %{kind: "plan", rev: 1}] =
             root |> Orchestrator.list() |> Enum.sort_by(& &1.kind)

    refute Enum.any?(Ash.read!(LedgerEntry), &(&1.kind == "notes" or &1.state == "finished"))
  end

  @tag scenario: "coding-loop/FR-196/S8"
  test "lane mode needs no runner", %{dir: dir} do
    root = fixture(dir)

    for key <- ["a", "b", "c"],
        do: {:ok, _} = Orchestrator.put(root, "lane", key, "lane/#{key}", person: "ann")

    {:ok, _} = Orchestrator.put(root, "merge", "a", "after b", person: "ann")

    body = loop!(root, "brief", ["--orchestrator"])

    assert body =~ "loops:\n  (none)\n"
    assert body =~ "lanes:\n  lane a running rev 0 by ann: lane/a\n  lane b running"
    assert body =~ "merge queue:\n  merge a queued rev 0 by ann: after b\n"
    assert Ash.read!(Loop) == [] and Ash.read!(TaskRun) == []
  end
end
