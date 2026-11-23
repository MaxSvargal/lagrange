defmodule Lagrange.Loop.DecisionSchemaTest do
  # protects: coding-loop/FR-229 a decision carries what, why, evidence and
  # undo, and a reversal marks the decision it reverses.
  use Lagrange.Loop.Case, async: false, reason: "changes the process working directory"

  import ExUnit.CaptureIO

  alias Lagrange.Loop.Orchestrator
  alias Lagrange.Loop.Store.LedgerEntry

  defp fixture(dir) do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}}, config: "[]")
    File.cd!(root, fn -> File.cwd!() end)
  end

  defp loop!(root, args) do
    File.cd!(root, fn -> capture_io(fn -> Mix.Tasks.Lagrange.Loop.run(args) end) end)
  end

  defp data(fields \\ %{}) do
    Map.merge(
      %{
        "what" => "hold x until y lands",
        "why" => "x reads y's table",
        "evidence" => ["0a1b2c3d", "openspec/changes/x/design.md:12"],
        "undo" => "mix lagrange.loop hold release x"
      },
      fields
    )
  end

  @tag scenario: "coding-loop/FR-229/S1"
  test "a complete decision is stored", %{dir: dir} do
    root = fixture(dir)
    loop!(root, ["ledger", "put", "decision", "d1", "hold x", "--data", JSON.encode!(data())])

    out = loop!(root, ["ledger", "list"])
    assert out =~ "what: hold x until y lands"
    assert out =~ "why: x reads y's table"
    assert out =~ "evidence: 0a1b2c3d, openspec/changes/x/design.md:12"
    assert out =~ "undo: mix lagrange.loop hold release x"
  end

  @tag scenario: "coding-loop/FR-229/S2"
  test "a missing field is named", %{dir: dir} do
    root = fixture(dir)

    assert_raise Mix.Error, ~r/needs undo/, fn ->
      loop!(root, [
        "ledger",
        "put",
        "decision",
        "d1",
        "x",
        "--data",
        JSON.encode!(Map.delete(data(), "undo"))
      ])
    end

    error =
      assert_raise Mix.Error, fn ->
        loop!(root, [
          "ledger",
          "put",
          "decision",
          "d2",
          "x",
          "--data",
          JSON.encode!(data(%{"evidence" => ["see chat"]}))
        ])
      end

    assert error.message =~ ~s("see chat")
    assert error.message =~ "a sha, a ledger key"
    assert error.message =~ "an event id"
    assert error.message =~ "a repository path"
    assert Orchestrator.list(root) == []
  end

  @tag scenario: "coding-loop/FR-229/S3"
  test "a reversal marks the earlier decision", %{dir: dir} do
    root = fixture(dir)
    {:ok, d1} = Orchestrator.put(root, "decision", "d1", "hold x", data: data())

    {:ok, _} =
      Orchestrator.put(root, "decision", "d2", "release x",
        data: data(%{"what" => "release x", "undo" => "none", "reverses" => "d1"})
      )

    brief = loop!(root, ["brief", "--orchestrator"])
    assert brief =~ ~r/decision d1 .* reversed by d2/
    assert brief =~ "undo: none"

    assert %{text: "hold x", rev: 0, data: data} = Ash.get!(LedgerEntry, d1.id)
    assert data == d1.data
    assert {:error, reason} = Orchestrator.put(root, "decision", "d1", "drop x", data: data())
    assert reason =~ "unchangeable"
  end
end
