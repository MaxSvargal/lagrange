defmodule Lagrange.Loop.AnswerCauseTest do
  # protects: coding-loop/FR-433 one answer resolves every ask of a cause, each
  # run as its own answer would, and names the runs it leaves.
  use Lagrange.Loop.Case,
    async: false,
    reason: "the answer runs mix lagrange.loop in the repository, which changes the process cwd"

  import ExUnit.CaptureIO

  alias Lagrange.Loop.{Causes, Decide, Inbox}
  alias Lagrange.Loop.Store.{Event, Item, Loop, LoopMove, TaskRun}

  @shape "change CHANGE task TASK needs N tokens more than its budget; split it?"

  defp ask(change, n),
    do: "change #{change} task #{n}.1 needs #{900 + n * 7} tokens more than its budget; split it?"

  # A change a live loop holds parks on that loop (`coding-loop/FR-293`).
  defp parked!(root, change, n) do
    loop =
      case LoopMove.holding(root, [change]) do
        [{_, held, _}] ->
          held

        [] ->
          Ash.create!(Loop, %{repo_root: root, changes: [change], base: "main", kind: "code"},
            action: :start
          )
      end

    run =
      Ash.create!(
        TaskRun,
        %{
          loop_id: loop.id,
          repo_root: root,
          change: change,
          task: "#{n}.1",
          branch: "loop/#{change}/#{String.slice(loop.id, 0, 8)}"
        },
        action: :start
      )

    if loop.outcome != :waiting, do: Ash.update!(loop, %{outcome: :waiting}, action: :finish)
    Ash.update!(run, %{ask: ask(change, n)}, action: :park)
  end

  defp loop!(root, args) do
    File.cd!(root, fn -> capture_io(fn -> Mix.Tasks.Lagrange.Loop.command(args, []) end) end)
  end

  defp answer!(root, id, args), do: loop!(root, ["answer", "--cause", id | args])

  defp cause(root), do: Enum.find(Causes.all(root, []), &(&1.kind == :cause))

  defp decision(run) do
    Item
    |> Ash.read!()
    |> Enum.find(&(&1.target == "ask:" <> run.id))
    |> then(&(&1 && &1.decision))
  end

  defp interventions(root) do
    Event
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.read!()
    |> Enum.filter(&(&1.kind == "intervention"))
  end

  defp short(run), do: String.slice(run.id, 0, 8)

  @tag scenario: "coding-loop/FR-433/S1"
  test "47 asks, one answer", %{dir: dir} do
    names = for i <- 1..12, do: "alpha-#{<<?a + i>>}"
    root = repo!(dir, %{})
    runs = for i <- 1..47, do: parked!(root, Enum.at(names, rem(i, 12)), i)
    assert %{id: id, shape: @shape} = cause(root)

    out = answer!(root, id, ["continue", "--by", "orchestrator"])

    for run <- runs, do: assert(out =~ "run #{short(run)}: answer recorded")
    assert out =~ "47 of 47 runs answered"
    assert Enum.all?(runs, &(decision(&1) == "continue"))
    assert [%{data: %{"command" => "answer", "by" => "orchestrator"}}] = interventions(root)
    assert Enum.all?(recorded(root), &(&1.data["cause"] == id))
    assert length(recorded(root)) == 47
    assert Causes.all(root, []) == []
    refute loop!(root, ["inbox"]) =~ "split it?"
  end

  @tag scenario: "coding-loop/FR-433/S2"
  test "a run that moved on is skipped", %{dir: dir} do
    root = repo!(dir, %{})
    [one, two, three] = for {c, n} <- [{"a", 1}, {"b", 2}, {"c", 3}], do: parked!(root, c, n)
    assert %{id: id} = cause(root)
    {:ok, :decided, _} = Decide.decide(root, {:run, two.id}, "split")

    out = answer!(root, id, ["continue"])

    assert [decision(one), decision(two), decision(three)] == ["continue", "split", "continue"]
    assert out =~ "run #{short(two)}: no longer waiting"
    assert out =~ "2 of 3 runs answered"
  end

  @tag scenario: "coding-loop/FR-433/S3"
  test "an unknown cause", %{dir: dir} do
    root = repo!(dir, %{})
    runs = for {c, n} <- [{"a", 1}, {"b", 2}], do: parked!(root, c, n)

    error =
      assert_raise Mix.Error, fn -> answer!(root, "00000000", ["continue"]) end

    assert error.message =~ "00000000"
    assert Enum.all?(runs, &(decision(&1) == nil))
  end

  @tag scenario: "coding-loop/FR-433/S4"
  test "a person's ask in the cause", %{dir: dir} do
    root = repo!(dir, %{})
    [one, two, three] = for {c, n} <- [{"a", 1}, {"b", 2}, {"c", 3}], do: parked!(root, c, n)
    {:ok, _} = Decide.escalate(root, {:run, three.id})
    assert %{id: id} = cause(root)

    out = answer!(root, id, ["continue", "--by", "orchestrator"])

    assert [decision(one), decision(two), decision(three)] == ["continue", "continue", nil]
    assert out =~ "run #{short(three)}: left for the person"
    assert out =~ "2 of 3 runs answered"
  end

  test "an ask group of one change is answered by its ID", %{dir: dir} do
    root = repo!(dir, %{})
    runs = for n <- 1..2, do: parked!(root, "a", n)
    assert [%{kind: :group, id: id}] = Causes.all(root, [])

    answer!(root, id, ["continue"])
    assert Enum.all?(runs, &(decision(&1) == "continue"))
    assert Inbox.waiting(root) != []
  end

  test "the delivered answer carries the cause", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["2.1 Edit `lib/a.ex`"])}})

    {{:ok, :waiting, loop}, script} =
      run_loop(root, ["c"], [
        %{write: %{"lib/a.ex" => "wip", "openspec/changes/c/scr/001-why.md" => "evidence"}}
      ])

    [run] = runs(loop)
    {:ok, :decided, _} = Decide.decide(root, {:run, run.id}, "use the sku")
    [item] = Item |> Ash.read!() |> Enum.filter(&(&1.target == "ask:" <> run.id))
    Ash.update!(item, %{data: Map.put(item.data, "cause", "0badf00d")}, action: :fold)

    _ =
      Lagrange.Loop.Delivery.deliver(root, run.id,
        agent: ScriptedAgent,
        agent_opts: [script: script],
        check: fn dir, _gate, _base, _opts -> check(dir) end
      )

    assert [%{data: %{"answer" => "use the sku", "cause" => "0badf00d"}}] =
             events(loop, "answered")
  end

  defp recorded(root) do
    for {_run, item} <- Lagrange.Loop.Delivery.recorded(root), do: item
  end
end
