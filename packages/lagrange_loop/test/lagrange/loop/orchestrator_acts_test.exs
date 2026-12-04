defmodule Lagrange.Loop.OrchestratorActsTest do
  # protects: coding-loop/FR-197 every act of a client is recorded under a
  # person, a surface and a session, and a coder or the runner is refused
  # the ledger.
  use Lagrange.Loop.Case, async: false

  import ExUnit.CaptureIO

  alias Lagrange.Loop.{Decide, Orchestrator, Priority}
  alias Lagrange.Loop.Store.{Item, LedgerEntry}

  defp fixture(dir) do
    root = repo!(dir, %{"c1" => planned(), "c2" => planned()})
    File.cd!(root, fn -> File.cwd!() end)
  end

  defp loop!(root, cmd, args) do
    File.cd!(root, fn -> capture_io(fn -> Mix.Tasks.Lagrange.Loop.run([cmd | args]) end) end)
  end

  defp lines(out), do: String.split(out, "\n", trim: true)

  defp short(item), do: String.slice(item.id, 0, 8)

  defp question!(root, reason) do
    Ash.create!(
      Item,
      %{repo_root: root, kind: "question", addressee: "orchestrator", reason: reason},
      action: :open
    )
  end

  @tag scenario: "coding-loop/FR-197/S4"
  test "who did what is recorded per person", %{dir: dir} do
    LagrangeTestKit.Env.with_env(%{"LAGRANGE_SESSION_ID" => nil})
    root = fixture(dir)
    q1 = question!(root, "which table holds the rows?")
    q2 = question!(root, "which lane lands first?")

    # ann through the MCP surface: the calls its tools make.
    ann = [person: "ann", surface: "mcp", session: "s-ann"]
    :ok = Orchestrator.act(root, "decide", short(q1), ann)
    {:ok, :decided, :ok} = Decide.decide(root, {:item, q1.id}, "rows", ann)
    :ok = Orchestrator.act(root, "priority", "c1 2", ann)
    {:ok, _} = Priority.set(root, "c1", 2, actor: :person)

    {:ok, _} =
      Orchestrator.put(root, "decision", "d1", "c1 first",
        person: "ann",
        surface: "mcp",
        data: %{"what" => "w", "why" => "y", "evidence" => ["a.ex"], "undo" => "none"}
      )

    # bo through the command line.
    LagrangeTestKit.Env.with_env(%{"LAGRANGE_PERSON" => "bo"})
    loop!(root, "decide", [short(q2), "lane x"])
    loop!(root, "priority", ["c2", "3"])

    loop!(root, "ledger", [
      "put",
      "decision",
      "d2",
      "c2 next",
      "--data",
      ~s({"what":"w","why":"y","evidence":["a.ex"],"undo":"none"})
    ])

    ann = lines(loop!(root, "log", ["--person", "ann"]))
    bo = lines(loop!(root, "log", ["--person", "bo"]))

    assert [decide, priority, decision] = ann
    assert decide =~ "ann mcp session s-ann: decide #{short(q1)}"
    assert priority =~ "ann mcp session s-ann: priority c1 2"
    assert decision =~ "ann mcp: ledger put decision d1 rev 0"
    assert [decide, priority, decision] = bo
    assert decide =~ "bo cli: decide #{short(q2)} lane x"
    assert priority =~ "bo cli: priority c2 3"
    assert decision =~ "bo cli: ledger put decision d2 rev 0"
    refute Enum.any?(ann, &(&1 =~ "bo")) or Enum.any?(bo, &(&1 =~ "ann"))

    assert %{decided_by: "ann", decided_surface: "mcp", decided_session: "s-ann"} =
             Ash.get!(Item, q1.id)

    assert %{decided_by: "bo", decided_surface: "cli"} = Ash.get!(Item, q2.id)
  end

  @tag scenario: "coding-loop/FR-197/S5"
  test "the person name can be set", %{dir: dir} do
    root = fixture(dir)

    LagrangeTestKit.Env.with_env(%{
      "USER" => "svc",
      "LOGNAME" => "svc",
      "LAGRANGE_PERSON" => "ann"
    })

    loop!(root, "ledger", ["put", "plan", "p1", "land c1"])
    loop!(root, "priority", ["c1", "1"])

    assert [%{person: "ann"}] = Orchestrator.list(root)
    assert [_, _] = lines(loop!(root, "log", ["--person", "ann"]))
    assert loop!(root, "log", ["--person", "svc"]) =~ "no act of svc"
  end

  @tag scenario: "coding-loop/FR-197/S6"
  test "a coder or the runner is not an orchestrator client", %{dir: dir} do
    root = fixture(dir)
    {:ok, _} = Orchestrator.put(root, "plan", "p1", "land c1", person: "ann")

    for actor <- ["agent", "runner"] do
      LagrangeTestKit.Env.with_env(%{"GATEHOUSE_ACTOR" => actor})
      refusal = ~r/GATEHOUSE_ACTOR is #{actor}: .* not an orchestrator client/

      assert_raise Mix.Error, refusal, fn ->
        loop!(root, "ledger", ["put", "lane", "x", "lane/x"])
      end

      assert_raise Mix.Error, refusal, fn -> loop!(root, "ledger", ["done", "plan", "p1"]) end
      assert {:error, reason} = Orchestrator.put(root, "decision", "d", "x", surface: "mcp")
      assert reason =~ refusal
    end

    assert [%{kind: "plan", key: "p1", state: "open", rev: 0}] = Ash.read!(LedgerEntry)
  end
end
