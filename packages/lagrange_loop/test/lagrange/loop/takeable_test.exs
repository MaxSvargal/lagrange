defmodule Lagrange.Loop.TakeableTest do
  # protects: coding-loop/FR-10400 the watch's pick and the run read one answer
  # of which tasks a run can take now; a change with none takes no slot.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Tasks

  @done %{"done" => "b", "fragile" => "nothing", "next" => "nothing"}

  defp task(id, text \\ "Build it", change \\ "c"),
    do: %{
      change: change,
      id: id,
      text: text,
      line: id |> String.replace(".", "") |> String.to_integer()
    }

  defp run(task, ask \\ nil), do: %{id: "run#{task}0000", change: "c", task: task, ask: ask}

  @tag scenario: "coding-loop/FR-10400/S1"
  @tag subject: "coding-loop/FR-10400/S1/each-wait-kind"
  test "the pick starts no loop for a change with only waiting tasks and runs the other",
       %{dir: dir} do
    root =
      repo!(dir, %{
        "a" =>
          planned("status: approved\n", %{
            tasks: tasks(["1.1 After `other` lands build `lib/a.ex`"])
          }),
        "b" => planned("status: approved\n", %{tasks: tasks(["1.1 Build `lib/b.ex`"])}),
        "other" => planned("status: draft\n", %{tasks: tasks(["1.1 Other work"])})
      })

    decision = tick(root)

    assert List.flatten(decision.start) == ["b"]
    assert {"a", "task 1.1 waits for other to land" <> _} = List.keyfind(decision.waiting, "a", 0)
    assert_received {:started, "code", ["b"], started}
    refute_received {:started, "code", _, _}

    {{:ok, :converged, loop}, _script} =
      run_loop(root, ["b"], [%{write: %{"lib/b.ex" => "b"}, note: @done}], loop: started[:loop])

    assert [%{change: "b", task: "1.1"}] = runs(loop)
  end

  @tag scenario: "coding-loop/FR-10400/S1"
  @tag subject: "coding-loop/FR-10400/S1/a-person-marker"
  test "a person marker and an after: on an open person task hold their tasks", %{dir: dir} do
    lines = ["1.1 Approve the plan {person: owner}", "1.2 Build `lib/a.ex` {after: 1.1}"]
    root = repo!(dir, %{"c" => planned("status: approved\n", %{tasks: tasks(lines)})})

    assert {[],
            [
              {%{id: "1.1"}, "attended" <> _, :skip},
              {%{id: "1.2"}, "waits on after:1.1" <> _, :skip}
            ]} =
             Tasks.takeable(root, root, ["c"])
  end

  @tag scenario: "coding-loop/FR-10400/S1"
  @tag subject: "coding-loop/FR-10400/S1/the-pick"
  test "each wait kind of the store holds what it names and nothing else" do
    open = [task("1.1"), task("1.2"), task("2.1"), task("2.2", "Build after 1.1")]

    cases = [
      {"a waiting run without an ask holds its task", [run("1.1")], %{},
       [{"1.1", {:run, "run1.10000"}}]},
      {"a waiting run with an ask holds the change", [run("2.1", "which?")], %{},
       for(t <- open, do: {t.id, {:park, "run2.10000"}})},
      {"a run on every open task holds the change", Enum.map(open, &run(&1.id)), %{},
       for(t <- open, do: {t.id, {:park, "run1.10000"}})},
      {"a wait on a change unmet at the base holds every later task", [],
       %{{"c", "2.1"} => "change:other"},
       [{"2.1", {:wait, :change}}, {"1.1", :behind}, {"1.2", :behind}, {"2.2", :behind}]},
      {"a wait on a task holds its group and the tasks naming it", [],
       %{{"c", "1.1"} => "after:other 3.1"},
       [{"1.1", {:wait, "3.1"}}, {"1.2", :behind}, {"2.2", :behind}]},
      {"nothing waits", [], %{}, []}
    ]

    for {name, runs, unmet, held} <- cases do
      {take, got} = Tasks.held(open, [], runs, unmet)

      got =
        for {t, _reason, by} <- got,
            do: {t.id, with({kind, %{id: id}} <- by, do: {kind, id})}

      assert got == held, name

      assert Enum.map(take, & &1.id) ==
               for(t <- open, t.id not in Enum.map(held, &elem(&1, 0)), do: t.id),
             name
    end
  end
end
