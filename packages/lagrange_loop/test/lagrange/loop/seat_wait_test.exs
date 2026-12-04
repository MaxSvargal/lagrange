# protects: coding-loop/FR-1511 a heavy-seat wait that runs out parks the loop, it does not end it
defmodule Lagrange.Loop.SeatWaitTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Decide, Inbox, SeatWait}
  alias Lagrange.Loop.Store.TaskRun

  @tag scenario: "coding-loop/FR-1511/S1"
  test "a seat held past the wait parks the loop, and a later run resumes its gate", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 Build the lot"])}})
    {:ok, held} = Agent.start_link(fn -> true end)

    check = fn wt, _gate, _base, _opts ->
      if Agent.get(held, & &1),
        do: %{passed: false, gaming: false, findings: [], failing: [], environment: :heavy_run},
        else: check(wt)
    end

    {{:ok, :waiting, loop}, _script} = run_loop(root, ["c"], [], check: check)

    assert [ran_out] = events(loop, "wait_ran_out")
    assert ran_out.data["on"] == "heavy_run"
    assert [run] = Inbox.waiting(root)
    assert run.kind == "heavy_run"
    assert run.ask =~ "heavy seat"
    assert Decide.addressee(root, run) == "orchestrator"
    assert File.dir?(loop.worktree)

    Agent.update(held, fn _ -> false end)

    {{:ok, _outcome, again}, _script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}], check: check, loop: loop)

    assert Ash.get!(TaskRun, run.id).state == :converged
    refute Enum.any?(events(again, "held"), &(&1.data["run"] == run.id))

    assert Enum.any?(
             events(loop, "answered"),
             &(&1.task_run_id == run.id and &1.data["answer"] == "resume" and
                 &1.data["answered_by"] == SeatWait.rule())
           )
  end
end
