defmodule Lagrange.Loop.DispatchersTest do
  # protects: coding-loop/FR-014 two chats at once answer an ask once, and a
  # change has one live loop.
  use Lagrange.Loop.Case, async: false, reason: "two connections decide one row at once"

  alias Lagrange.Loop.Decide
  alias Lagrange.Loop.Store.{Item, LoopMove, TaskRun}

  # Both acts start together.
  defp at_once(acts) do
    tasks = for act <- acts, do: Task.async(fn -> receive(do: (:go -> act.())) end)
    Enum.each(tasks, &send(&1.pid, :go))
    Task.await_many(tasks, 30_000)
  end

  @tag scenario: "coding-loop/FR-014/S1"
  @tag :real_schemas
  test "two answers at once", %{dir: dir} do
    root = Path.join(dir, "product")
    me = self()

    for n <- 1..10 do
      loop = parked_loop!(root, "c#{n}")

      run =
        TaskRun
        |> Ash.create!(
          %{loop_id: loop.id, repo_root: root, change: "c#{n}", task: "1.1", branch: "loop/c"},
          action: :start
        )
        |> Ash.update!(%{ask: "which lot?"}, action: :park)

      effect = fn {:run, run, _item}, answer ->
        send(me, {:resumed, run.id, answer})
        {:ok, Ash.update!(run, %{}, action: :resume)}
      end

      results =
        at_once(
          for {person, text} <- [{"ann", "the first"}, {"bo", "the second"}] do
            fn ->
              Decide.decide(root, {:run, run.id}, text,
                person: person,
                surface: "mcp",
                effect: effect
              )
            end
          end
        )

      assert [{:ok, :decided, _}] = Enum.filter(results, &match?({:ok, _, _}, &1))
      assert [{:error, refusal}] = Enum.filter(results, &match?({:error, _}, &1))

      id = run.id
      assert_received {:resumed, ^id, won}
      refute_received {:resumed, ^id, _}
      assert refusal =~ ~r/^already decided by (ann|bo) at .*: #{won}$/

      assert [%{decision: ^won, decided_surface: "mcp"}] =
               Item |> Ash.read!() |> Enum.filter(&(&1.target == "ask:" <> id))
    end

    # The row of the loop's own question exists before either act: only the
    # row lock keeps the second act out.
    for n <- 1..20 do
      item =
        Ash.create!(
          Item,
          %{repo_root: root, kind: "question", addressee: "orchestrator", reason: "which #{n}?"},
          action: :open
        )

      results =
        at_once(
          for {person, text} <- [{"ann", "yes"}, {"bo", "no"}] do
            fn -> Decide.decide(root, {:item, item.id}, text, person: person) end
          end
        )

      assert [{:ok, :decided, :ok}] = Enum.filter(results, &match?({:ok, _, _}, &1))

      assert [{:error, "already decided by " <> _}] =
               Enum.filter(results, &match?({:error, _}, &1))
    end
  end

  @tag scenario: "coding-loop/FR-014/S2"
  test "a second start", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})
    root = File.cd!(root, fn -> File.cwd!() end)

    assert {:ok, live} =
             LoopMove.start(%{repo_root: root, changes: ["c"], base: "main", kind: "code"})

    trees = git!(root, ["worktree", "list"])

    assert {{:refused, reasons}, script} = run_loop(root, ["c"], [])
    assert Enum.join(reasons, "\n") =~ live.id
    assert ScriptedAgent.requests(script) == []
    assert git!(root, ["worktree", "list"]) == trees
  end
end
