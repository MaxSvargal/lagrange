defmodule Lagrange.Loop.TakeableCostTest do
  # guards: coding-loop/FR-10400 a watch tick whose reading of the takeable
  # tasks evaluates the configuration once or more for each open change, and
  # coding-loop/FR-12416 one that walks the history again for each wait.
  use Lagrange.Loop.Case,
    async: false,
    reason: "it sets trace patterns, which the whole VM shares"

  alias Lagrange.Loop.{Git, Tasks}
  alias Lagrange.Loop.Store.Event

  @tag scenario: ["coding-loop/FR-12416/S1", "coding-loop/FR-12416/S2"]
  test "more changes cost no more settings reads and any number of waits one walk of the history",
       %{dir: dir} do
    ids = for n <- 1..6, do: "c#{n}"
    plan = planned("status: approved\n", %{tasks: tasks(["1.1 Build `lib/a.ex`"])})
    root = repo!(dir, Map.new(ids, &{&1, plan}))

    write!(root, "lib/a.ex", "met")
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "Build a\n\nChange: an-other\nTask: 1.1"])

    for {id, wait} <- [{"c1", "an-other 9.9"}, {"c2", "an-other 1.10"}, {"c3", "an-other 1.1"}] do
      held = %{"verdict" => "held", "hold" => "after:" <> wait}
      row = %{repo_root: root, change: id, task: "1.1", kind: "verdict", data: held}
      Ash.create!(Event, row, action: :record)
    end

    {{take, held}, calls} = calls(fn -> Tasks.takeable(root, root, ids) end)

    assert Enum.map(take, & &1.change) == ~w(c3 c4 c5 c6)
    assert [{%{change: "c1"}, _, {:wait, _}}, {%{change: "c2"}, _, {:wait, _}}] = held
    {_, one} = calls(fn -> Tasks.takeable(root, root, ["c6"]) end)
    assert reads(calls) == reads(one)
    assert length(for {Git, :run, [_, ["log" | _]]} = c <- calls, do: c) == 1
  end

  defp reads(calls), do: length(for {Gatehouse.OpenSpec, :settings, _} <- calls, do: 1)

  defp calls(fun) do
    patterns = [{Gatehouse.OpenSpec, :settings, 1}, {Git, :run, 2}]
    for {m, _, _} = p <- patterns, Code.ensure_loaded!(m), do: :erlang.trace_pattern(p, true, [])

    task =
      Task.async(fn ->
        receive do: (:go -> fun.())
      end)

    :erlang.trace(task.pid, true, [:call])
    send(task.pid, :go)
    result = Task.await(task, 60_000)
    ref = :erlang.trace_delivered(task.pid)
    receive do: ({:trace_delivered, _, ^ref} -> :ok)
    for p <- patterns, do: :erlang.trace_pattern(p, false, [])
    {result, drain([])}
  end

  defp drain(acc) do
    receive do
      {:trace, _, :call, call} -> drain([call | acc])
    after
      0 -> Enum.reverse(acc)
    end
  end
end
