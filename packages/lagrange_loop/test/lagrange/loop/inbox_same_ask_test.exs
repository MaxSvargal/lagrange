defmodule Lagrange.Loop.InboxSameAskTest do
  # protects: coding-loop/FR-313 copies of one ask are one inbox entry and
  # one answer.
  use Lagrange.Loop.Case, async: false

  require Ash.Query

  alias Lagrange.Loop.{Inbox, Runner}
  alias Lagrange.Loop.Store.{Event, Loop, TaskRun}

  defp ask(tokens, id),
    do: "the plan needs #{tokens} tokens more than its budget; run #{id} stops here"

  # A waiting run of `change` and `task` with `ask` on a loop of its own.
  defp waiting!(root, change, task, ask) do
    loop =
      Ash.create!(Loop, %{repo_root: root, changes: [change], base: "main", kind: "plan"},
        action: :start
      )

    run =
      Ash.create!(
        TaskRun,
        %{
          loop_id: loop.id,
          repo_root: root,
          change: change,
          task: task,
          branch: "plan/#{change}/#{String.slice(loop.id, 0, 8)}"
        },
        action: :start
      )

    Ash.update!(run, %{ask: ask}, action: :park)
  end

  defp short(run), do: String.slice(run.id, 0, 8)

  defp entries_of(root, change),
    do: root |> Inbox.entries([]) |> Enum.filter(&(&1.change == change))

  @tag scenario: "coding-loop/FR-313/S1"
  test "copies list once", %{dir: dir} do
    root = Path.join(dir, "product")
    a = waiting!(root, "c", "plan", ask(1200, "1a2b3c4d"))
    b = waiting!(root, "c", "plan", ask(5400, "9f8e7d6c"))
    c = waiting!(root, "c", "plan", ask(77, "0badf00d"))
    other = waiting!(root, "c", "plan", "which table holds the price?")

    entries = entries_of(root, "c")
    assert length(entries) == 2
    assert [group] = Enum.filter(entries, &(&1.reason =~ "3 runs"))
    assert group.evidence == "mix lagrange.loop log #{String.slice(c.loop_id, 0, 8)}"
    assert group.reason =~ short(a)
    assert group.reason =~ short(b)
    assert group.reason =~ "77 tokens"
    assert [single] = Enum.reject(entries, &(&1 == group))
    assert single.reason == other.ask
  end

  @tag scenario: "coding-loop/FR-313/S3"
  test "other tasks stay apart", %{dir: dir} do
    root = Path.join(dir, "product")
    first = waiting!(root, "c", "1.1", ask(10, "1a2b3c4d"))
    second = waiting!(root, "c", "1.2", ask(20, "9f8e7d6c"))

    entries = entries_of(root, "c")
    assert length(entries) == 2
    refute Enum.any?(entries, &(&1.reason =~ "runs wait"))

    assert Inbox.withdraw_group(root, first, first.ask) == []
    assert Ash.get!(TaskRun, second.id).state == :waiting
  end

  @tag scenario: "coding-loop/FR-313/S2"
  test "one answer settles the copies", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["2.1 Edit `lib/a.ex`"])}})

    {{:ok, :waiting, loop}, script} =
      run_loop(root, ["c"], [
        %{write: %{"lib/a.ex" => "wip", "openspec/changes/c/scr/001-why.md" => "evidence"}},
        %{write: %{"lib/a.ex" => "a"}}
      ])

    [answered] = runs(loop)
    copies = for _ <- 1..2, do: waiting!(root, "c", answered.task, answered.ask)
    elsewhere = waiting!(root, "d", answered.task, answered.ask)
    assert [_] = Enum.filter(entries_of(root, "c"), &(&1.reason =~ "3 runs"))

    assert {:ok, :converged} =
             Runner.answer(root, short(answered), "split",
               agent: ScriptedAgent,
               agent_opts: [script: script],
               check: fn d, _g, _b, _o -> check(d) end
             )

    for copy <- copies do
      run = Ash.get!(TaskRun, copy.id)
      refute run.state == :waiting
      assert run.ask == "withdrawn: answered through #{short(answered)}"

      assert [%{data: %{"withdrawn" => id}}] =
               Event
               |> Ash.Query.for_read(:in_repo, %{repo_root: root})
               |> Ash.Query.filter(kind == "skipped" and task_run_id == ^copy.id)
               |> Ash.read!()

      assert id == copy.id
    end

    assert entries_of(root, "c") == []
    assert Ash.get!(TaskRun, elsewhere.id).state == :waiting
  end
end
