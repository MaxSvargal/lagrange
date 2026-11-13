# protects: coding-loop/FR-363 a task with a waiting run starts no session in a later run, and a repeated ask is one counted item
defmodule Lagrange.Loop.ParkedTaskHoldTest do
  use Lagrange.Loop.Case, async: false

  alias Lagrange.Loop.{Inbox, Runner}
  alias Lagrange.Loop.Store.{Item, Loop, TaskRun}

  require Ash.Query

  @budget "[session_tokens: 220_000, soft_share: 0.8]"

  defp overflow(tokens),
    do:
      "overflow: choose continue, split or rewrite for task 2.1 (the prompt needs #{tokens} tokens of 220000)"

  # A waiting run of `change` and `task` with `ask` on a loop of its own.
  defp waiting!(root, change, task, ask) do
    loop =
      Ash.create!(Loop, %{repo_root: root, changes: [change], base: "main", kind: "code"},
        action: :start
      )

    run =
      Ash.create!(
        TaskRun,
        %{loop_id: loop.id, repo_root: root, change: change, task: task, branch: "b"},
        action: :start
      )

    Ash.update!(run, %{ask: ask}, action: :park)
  end

  defp short(run), do: String.slice(run.id, 0, 8)

  defp root!(dir) do
    repo!(
      dir,
      %{
        "x" => %{tasks: "## 2. Work\n\n- [ ] 2.1 Build the lot\n- [ ] 2.2 Then\n"},
        "y" => %{tasks: "## 1. Work\n\n- [ ] 1.1 Edit `lib/y.ex`\n"}
      },
      config: @budget
    )
  end

  @tag scenario: "coding-loop/FR-363/S1"
  test "a restart meets a parked task: no session on it, the other change proceeds",
       %{dir: dir} do
    root = root!(dir)
    parked = waiting!(root, "x", "2.1", overflow(223_401))
    # Y waits only on a task this run does not pick: it is not held.
    _old = waiting!(root, "y", "0.9", "which table holds the price?")

    {{:ok, :waiting, loop}, script} = run_loop(root, ["x", "y"], [%{write: %{"lib/y.ex" => "y"}}])

    assert [request] = ScriptedAgent.requests(script)
    assert request.prompt =~ "lib/y.ex"
    refute request.prompt =~ "Build the lot"

    assert [held] = events(loop, "held")
    assert held.change == "x"
    assert held.data["reason"] == "waits on #{short(parked)}"
    assert held.data["run"] == parked.id
    assert Enum.map(runs(loop), &{&1.change, &1.state}) == [{"y", :converged}]
    assert Ash.get!(TaskRun, parked.id).state == :waiting
  end

  @tag scenario: "coding-loop/FR-363/S2"
  test "a repeat of the same shape is folded into one item that counts it", %{dir: dir} do
    root = Path.join(dir, "product")
    first = waiting!(root, "x", "2.1", overflow(223_401))
    second = waiting!(root, "x", "2.1", overflow(224_870))

    assert [entry] = root |> Inbox.entries([]) |> Enum.filter(&(&1.change == "x"))
    assert entry.reason =~ "raised 2 times"

    assert [item] =
             Item
             |> Ash.Query.for_read(:in_repo, %{repo_root: root})
             |> Ash.Query.filter(kind == "raised")
             |> Ash.read!()

    assert item.data["raised"] == 2
    assert item.data["run"] == second.id
    assert item.data["last_raised"] > item.data["first_raised"]
    assert entry.reason =~ item.data["last_raised"]
    assert item.reason == second.ask

    # Both runs still wait under the one item, so one answer still ends both.
    assert Enum.map(Inbox.waiting(root), & &1.id) == [first.id, second.id]
  end

  @tag scenario: "coding-loop/FR-363/S3"
  test "an answered task runs again", %{dir: dir} do
    root = root!(dir)

    note = %{
      "partial" => true,
      "done" => "half the lot",
      "not_done" => "the other half",
      "learned" => "lots are keyed by sku",
      "fragile" => "nothing",
      "next" => "write the rest"
    }

    {{:ok, :waiting, _loop}, script} =
      run_loop(root, ["x"], [
        %{write: %{"lib/a.ex" => "wip"}, calls: [100_000, 180_000, 181_000], soft_note: note},
        %{write: %{"lib/b.ex" => "b"}},
        %{write: %{"lib/a.ex" => "done"}}
      ])

    [run] = Inbox.waiting(root)
    assert run.task == "2.1"

    assert {:ok, _} =
             Runner.answer(root, short(run), "split",
               agent: ScriptedAgent,
               agent_opts: [script: script],
               check: fn d, _, _, _ -> check(d) end
             )

    refute Ash.get!(TaskRun, run.id).state == :waiting
    assert Inbox.items(root) |> Enum.filter(&(&1.kind == "raised")) == []

    {{:ok, _, again}, script} =
      run_loop(root, ["x"], [%{write: %{"lib/a.ex" => "a"}}, %{write: %{"lib/b.ex" => "b"}}])

    assert events(again, "held") == []
    assert ScriptedAgent.requests(script) != []
  end
end
