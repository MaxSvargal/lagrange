defmodule Lagrange.Loop.ItemDecisionTest do
  # protects: coding-loop/FR-206 the first valid act on a waiting item wins,
  # takes effect once, and a later act is told who decided; coding-loop/FR-2105
  # a run with a blank ask is answered and named.
  use Lagrange.Loop.Case, async: false

  import ExUnit.CaptureIO

  alias Lagrange.Loop.Decide
  alias Lagrange.Loop.Store.{Event, Item, Loop, TaskRun}

  defp waiting_run!(root, n), do: waiting_run!(root, n, "which table holds the rows of c#{n}?")

  defp waiting_run!(root, n, ask) do
    change = "c#{n}"
    loop = Ash.create!(Loop, %{repo_root: root, changes: [change], base: "main"}, action: :start)

    TaskRun
    |> Ash.create!(
      %{loop_id: loop.id, repo_root: root, change: change, task: "1.1", branch: "loop/#{change}"},
      action: :start
    )
    |> Ash.update!(%{ask: ask}, action: :park)
  end

  defp item!(root, addressee, reason) do
    Ash.create!(
      Item,
      %{repo_root: root, kind: "question", addressee: addressee, reason: reason},
      action: :open
    )
  end

  # The effect a decision takes: the run resumes once, and an event counts it.
  defp resume(root) do
    fn {:run, run, _item}, answer ->
      Ash.update!(run, %{}, action: :resume)

      Ash.create!(
        Event,
        %{repo_root: root, kind: "answered", data: %{"run" => run.id, "answer" => answer}},
        action: :record
      )

      {:ok, :running}
    end
  end

  defp events_of(root, kind) do
    Event |> Ash.read!() |> Enum.filter(&(&1.repo_root == root and &1.kind == kind))
  end

  # Both acts start together: each waits for the go before it decides.
  defp at_once(acts) do
    tasks =
      for act <- acts do
        Task.async(fn ->
          receive do
            :go -> act.()
          end
        end)
      end

    Enum.each(tasks, &send(&1.pid, :go))
    Task.await_many(tasks, 30_000)
  end

  defp loop!(root, args) do
    File.cd!(root, fn -> capture_io(fn -> Mix.Tasks.Lagrange.Loop.run(args) end) end)
  end

  @tag scenario: "coding-loop/FR-206/S1"
  @tag :real_schemas
  test "two clients answer at once", %{dir: dir} do
    root = Path.join(dir, "product")
    runs = for n <- 1..20, do: waiting_run!(root, n)

    for run <- runs do
      ann = fn ->
        Decide.decide(root, {:run, run.id}, "rows",
          person: "ann",
          surface: "mcp",
          effect: resume(root)
        )
      end

      bo = fn ->
        Decide.decide(root, {:run, run.id}, "items",
          person: "bo",
          surface: "cli",
          effect: resume(root)
        )
      end

      results = at_once([ann, bo])
      assert [{:ok, :decided, {:ok, :running}}] = Enum.filter(results, &match?({:ok, _, _}, &1))
      assert [{:error, refusal}] = Enum.filter(results, &match?({:error, _}, &1))

      [decided] =
        Item |> Ash.read!() |> Enum.filter(&(&1.target == "ask:" <> run.id))

      winner = %{"ann" => "rows", "bo" => "items"}[decided.decided_by]
      assert decided.decision == winner

      assert refusal =~
               ~r/^already decided by #{decided.decided_by} at \d{4}-\d\d-\d\d .*: #{winner}$/

      assert [_] = Enum.filter(events_of(root, "answered"), &(&1.data["run"] == run.id))

      assert [conflict] =
               Enum.filter(events_of(root, "item_conflict"), &(&1.data["item"] == decided.target))

      assert conflict.data["winner"] == decided.decided_by
      assert conflict.data["loser"] != decided.decided_by
      assert Ash.get!(TaskRun, run.id).state == :running
    end

    # The same race over 20 of the loop's own questions, whose row exists
    # before either act: only the row lock keeps the second act out.
    for n <- 1..20 do
      item = item!(root, "orchestrator", "question #{n}")

      results =
        at_once(
          for {person, answer} <- [{"ann", "yes"}, {"bo", "no"}] do
            fn -> Decide.decide(root, {:item, item.id}, answer, person: person) end
          end
        )

      assert [{:ok, :decided, :ok}] = Enum.filter(results, &match?({:ok, _, _}, &1))
      decided = Ash.get!(Item, item.id)

      assert [{:error, "already decided by " <> rest}] =
               Enum.reject(results, &match?({:ok, _, _}, &1))

      assert rest =~ ~r/^#{decided.decided_by} at .*: #{decided.decision}$/
      assert [_] = Enum.filter(events_of(root, "item_conflict"), &(&1.data["item"] == item.id))
    end
  end

  @tag scenario: "coding-loop/FR-2105/S1"
  test "a run that waits with a blank ask is answered and named", %{dir: dir} do
    root = Path.join(dir, "product")

    for {ask, n} <- Enum.with_index([nil, "", " ", "\n", "  \t\n"], 1) do
      run = waiting_run!(root, n, ask)

      assert {:ok, :decided, {:ok, :running}} =
               Decide.decide(root, {:run, run.id}, "rows",
                 person: "ann",
                 surface: "cli",
                 effect: resume(root)
               ),
             "ask #{inspect(ask)}"

      assert [%{reason: "the run waits with no recorded ask", decision: "rows"}] =
               Item |> Ash.read!() |> Enum.filter(&(&1.target == "ask:" <> run.id))

      assert Ash.get!(TaskRun, run.id).state == :running
      assert TaskRun.asked(run) == "the run waits with no recorded ask"
      assert %{reason: "the run waits with no recorded ask"} = Lagrange.Loop.Inbox.raised(run)
    end
  end

  @tag scenario: "coding-loop/FR-206/S2"
  test "a retry by the winner is idempotent", %{dir: dir} do
    root = Path.join(dir, "product")
    run = waiting_run!(root, 1)
    ann = [person: "ann", surface: "mcp", effect: resume(root)]

    assert {:ok, :decided, _} = Decide.decide(root, {:run, run.id}, "rows", ann)
    assert {:ok, :already_applied} = Decide.decide(root, {:run, run.id}, "rows", ann)

    assert [_] = events_of(root, "answered")
    assert [] = events_of(root, "item_conflict")
  end

  @tag scenario: "coding-loop/FR-206/S3"
  test "the winner cannot change the decision", %{dir: dir} do
    root = Path.join(dir, "product")
    run = waiting_run!(root, 1)
    ann = [person: "ann", surface: "mcp", effect: resume(root)]

    assert {:ok, :decided, _} = Decide.decide(root, {:run, run.id}, "rows", ann)
    assert {:error, refusal} = Decide.decide(root, {:run, run.id}, "items", ann)

    assert refusal =~ ~r/^already decided by ann at .*: rows$/
    assert [%{decision: "rows", decided_by: "ann"}] = Enum.filter(Ash.read!(Item), & &1.target)
    assert [_] = events_of(root, "answered")
  end

  @tag scenario: ["coding-loop/FR-206/S4", "coding-loop/FR-054/S3"]
  test "an invalid act does not win", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    root = File.cd!(root, fn -> File.cwd!() end)
    item = item!(root, "person", "the person's to decide: it changes the billing contract")
    id = String.slice(item.id, 0, 8)

    LagrangeTestKit.Env.with_env(%{"LAGRANGE_PERSON" => "orc"})

    assert_raise Mix.Error, ~r/addressed to the person.*escalation: the person's to decide/, fn ->
      loop!(root, ["decide", id, "keep it", "--by", "orchestrator"])
    end

    assert %{decision: nil, closed_at: nil} = Ash.get!(Item, item.id)

    LagrangeTestKit.Env.with_env(%{"LAGRANGE_PERSON" => "ann"})
    assert loop!(root, ["decide", id, "drop it"]) =~ "item #{id}: decided drop it"

    assert %{decision: "drop it", decided_by: "ann", decided_surface: "cli"} =
             decided = Ash.get!(Item, item.id)

    assert decided.closed_at
    assert [] = events_of(root, "item_conflict")
  end

  @tag scenario: "coding-loop/FR-206/S5"
  @tag :real_schemas
  test "a double approval takes effect once", %{dir: dir} do
    root = Path.join(dir, "product")
    me = self()

    approve = fn person ->
      fn ->
        Decide.decide(root, {:approval, "c1", "v1"}, "approve",
          person: person,
          addressee: "orchestrator",
          by: :orchestrator,
          effect: fn _, _ -> send(me, {:approved, person}) end
        )
      end
    end

    results = at_once([approve.("ann"), approve.("bo")])

    assert [{:ok, :decided, {:approved, winner}}] = Enum.filter(results, &match?({:ok, _, _}, &1))

    assert [{:error, "already decided by " <> rest}] =
             Enum.filter(results, &match?({:error, _}, &1))

    assert rest =~ ~r/^#{winner} at .*: approve$/
    assert_received {:approved, ^winner}
    refute_received {:approved, _}

    assert [%{decision: "approve", decided_by: ^winner}] =
             Enum.filter(Ash.read!(Item), &(&1.repo_root == root))
  end

  @tag scenario: "coding-loop/FR-206/S6"
  test "escalating a decided item is refused", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    root = File.cd!(root, fn -> File.cwd!() end)
    item = item!(root, "orchestrator", "which change goes first?")
    id = String.slice(item.id, 0, 8)

    assert {:ok, :decided, :ok} = Decide.decide(root, {:item, id}, "c1", person: "ann")

    LagrangeTestKit.Env.with_env(%{"LAGRANGE_PERSON" => "bo"})

    assert_raise Mix.Error, ~r/^already decided by ann at .*: c1$/, fn ->
      loop!(root, ["escalate", id])
    end

    assert %{addressee: "orchestrator", decided_by: "ann"} = Ash.get!(Item, item.id)

    assert [%{data: %{"winner" => "ann", "loser" => "bo", "command" => "escalate"}}] =
             events_of(root, "item_conflict")

    # An undecided item is re-addressed to the person.
    other = item!(root, "orchestrator", "which lane next?")
    assert {:ok, %{addressee: "person"}} = Decide.escalate(root, {:item, other.id}, person: "bo")
  end
end
