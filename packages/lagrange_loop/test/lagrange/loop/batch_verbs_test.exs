defmodule Lagrange.Loop.BatchVerbsTest do
  # protects: coding-loop/FR-12411 one call acts on several targets, tries
  # each, prints one line for each and fails when any was refused.
  use Lagrange.Loop.Case,
    async: false,
    reason: "the command runs mix lagrange.loop in the repository, which changes the process cwd"

  import ExUnit.CaptureIO

  alias Lagrange.Loop.Mcp
  alias Lagrange.Loop.Store.{Event, Item, Loop, TaskRun}

  setup %{dir: dir} do
    {:ok, root: repo!(dir, %{"c" => planned("status: approved\n", %{tasks: tasks(["1.1 One"])})})}
  end

  defp call(root, args) do
    File.cd!(root, fn ->
      with_io(fn ->
        try do
          Mix.Tasks.Lagrange.Loop.run(args)
          :ok
        rescue
          error in Mix.Error -> {:refused, error.message}
        end
      end)
    end)
  end

  defp lines(out, word), do: out |> String.split("\n") |> Enum.filter(&(&1 =~ word))

  defp loop!(root, change),
    do: Ash.create!(Loop, %{repo_root: root, changes: [change], base: "main"}, action: :start)

  defp waiting!(root, change) do
    TaskRun
    |> Ash.create!(
      %{
        loop_id: loop!(root, change).id,
        repo_root: root,
        change: change,
        task: "1.1",
        branch: "loop/#{change}"
      },
      action: :start
    )
    |> Ash.update!(%{ask: "which table holds the rows?"}, action: :park)
  end

  defp item!(root, addressee) do
    Ash.create!(
      Item,
      %{repo_root: root, kind: "question", addressee: addressee, reason: "ship it?"},
      action: :open
    )
  end

  defp decision(item), do: Ash.get!(Item, item.id).decision

  defp answers(root),
    do: for(i <- Ash.read!(Item), i.repo_root == root, i.decision, do: {i.target, i.decision})

  @tag scenario: "coding-loop/FR-12411/S1"
  test "eight changes are handed back in one call", %{root: root} do
    changes = for n <- 1..8, do: "c#{n}"
    for c <- changes, do: root |> loop!(c) |> Ash.update!(%{outcome: :failed}, action: :finish)

    {:ok, out} =
      call(root, ["resume", "--by", "orchestrator" | Enum.flat_map(changes, &["--change", &1])])

    said = lines(out, "back to the watch")
    assert length(said) == 8
    for {line, c} <- Enum.zip(said, changes), do: assert(line =~ "of change #{c} back")

    handed = for e <- Ash.read!(Event), e.repo_root == root, e.kind == "handed_back", do: e.change
    assert Enum.sort(handed) == changes
  end

  @tag scenario: "coding-loop/FR-12411/S2"
  test "one refusal stops neither of the others", %{root: root} do
    [first, person, third] =
      items = for a <- ~w(orchestrator person orchestrator), do: item!(root, a)

    ids = Enum.map(items, & &1.id)

    assert {{:refused, reason}, out} =
             call(root, ["decide" | ids] ++ ["yes", "--by", "orchestrator"])

    assert {decision(first), decision(person), decision(third)} == {"yes", nil, "yes"}
    assert [_, _] = lines(out, "decided yes")
    assert reason =~ person.id
    assert reason =~ "person"
    refute reason =~ first.id
  end

  @tag scenario: "coding-loop/FR-12411/S3"
  test "one run holds the whole text of its answer", %{root: root} do
    run = waiting!(root, "c")
    text = "the rows are in the orders table"

    assert {:ok, out} = call(root, ["answer", run.id, text])
    assert out =~ "answer recorded"
    assert answers(root) == [{"ask:" <> run.id, text}]
  end

  test "an answer whose text was not quoted records nothing", %{root: root} do
    run = waiting!(root, "c")

    assert {{:refused, reason}, _out} =
             call(root, ["answer", run.id, "use", "the", "orders", "table"])

    assert reason =~ "use, the, orders"
    assert reason =~ "quote"
    assert answers(root) == []
  end

  test "two runs take one answer through the MCP tool", %{root: root} do
    runs = for c <- ["c", "d"], do: waiting!(root, c)
    ids = Enum.map(runs, & &1.id)

    request = %{
      "jsonrpc" => "2.0",
      "id" => 1,
      "method" => "tools/call",
      "params" => %{"name" => "answer", "arguments" => %{"args" => ids ++ ["the orders table"]}}
    }

    File.cd!(root, fn -> Mcp.handle(JSON.encode!(request), root: root) end)

    assert Enum.sort(answers(root)) ==
             Enum.sort(for id <- ids, do: {"ask:" <> id, "the orders table"})
  end

  test "only resume takes several changes", %{root: root} do
    assert {{:refused, reason}, _out} =
             call(root, ["pause", "--change", "c", "--change", "d", "--lift", "when built"])

    assert reason =~ "pause takes one --change"
  end
end
