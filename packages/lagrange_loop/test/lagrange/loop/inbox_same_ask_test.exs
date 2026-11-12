defmodule Lagrange.Loop.InboxSameAskTest do
  # protects: coding-loop/FR-313 copies of one ask are one inbox entry and
  # one answer.
  use Lagrange.Loop.Case, async: false

  alias Lagrange.Loop.Inbox
  alias Lagrange.Loop.Store.{Loop, TaskRun}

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
    waiting!(root, "c", "1.1", ask(10, "1a2b3c4d"))
    waiting!(root, "c", "1.2", ask(20, "9f8e7d6c"))

    entries = entries_of(root, "c")
    assert length(entries) == 2
    refute Enum.any?(entries, &(&1.reason =~ "runs wait"))
  end
end
