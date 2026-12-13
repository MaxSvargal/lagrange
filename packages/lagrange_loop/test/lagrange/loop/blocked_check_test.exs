defmodule Lagrange.Loop.BlockedCheckTest do
  # protects: a blocked note that is not a blocker goes back to its session once,
  # and the same note again parks with the rule it broke (coding-loop/FR-780).
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Blocked, Inbox}

  defp note(blocked),
    do: %{"done" => "nothing", "fragile" => "nothing", "next" => "wait", "blocked" => blocked}

  # protects: coding-loop/FR-2045 a change with an in-progress or an indented
  # open task has not landed.
  @tag scenario: "coding-loop/FR-2045/S3"
  test "coding-loop/FR-2045/S3 a change with an in-progress task is not landed", %{dir: dir} do
    root = repo!(dir, %{"x" => %{tasks: "## 1. Work\n\n- [x] 1.1 One\n- [~] 1.2 Two\n"}})
    refute Blocked.lifted?(root, "main", "c", "change:x")

    write!(root, "openspec/changes/x/tasks.md", "## 1. Work\n\n- [x] 1.1 One\n  - [ ] 1.2 Two\n")
    git!(root, ["commit", "-q", "-am", "x: indent 1.2"])
    refute Blocked.lifted?(root, "main", "c", "change:x")

    write!(root, "openspec/changes/x/tasks.md", "## 1. Work\n\n- [x] 1.1 One\n- [X] 1.2 Two\n")
    git!(root, ["commit", "-q", "-am", "x: tick 1.2"])
    assert Blocked.lifted?(root, "main", "c", "change:x")
  end

  @tag scenario: "coding-loop/FR-780/S1"
  test "a note with no evidence resumes once, then parks quoting the rule", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    machine = note(%{"kind" => "data_loss", "text" => "drops the users table", "evidence" => ""})

    {{:ok, :waiting, loop}, script} =
      run_loop(root, ["c"], [%{note: machine}, %{note: machine}, %{write: %{"lib/a.ex" => "a"}}])

    [first, second] = ScriptedAgent.requests(script)
    assert second.resume == first.session
    assert second.prompt =~ "a blocked note names its evidence"

    [run] = runs(loop)
    assert run.state == :waiting
    assert run.ask =~ "blocked: task 1.1: data_loss: drops the users table (evidence: none)"
    assert run.ask =~ "the runner's rule: a blocked note names its evidence"
    assert [_] = events(loop, "blocked_check")
  end

  @tag scenario: "coding-loop/FR-780/S2"
  test "a queued gate is not a blocker: no ask, no resume, the gate judges the tree",
       %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})

    queued =
      note(%{"kind" => "needs_person", "evidence" => "Gate not run: queued behind a heavy run"})

    {{:ok, :converged, loop}, script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}, note: queued}])

    assert [_] = ScriptedAgent.requests(script)
    assert [%{state: :converged, ask: nil}] = runs(loop)
    assert events(loop, "blocked_check") == []
    assert Inbox.entries(root, []) == []
  end

  @tag scenario: "coding-loop/FR-780/S3"
  test "a declared test edit is not a person item", %{dir: dir} do
    root =
      repo!(dir, %{"c" => %{tasks: tasks(["1.1 One", "1.2 Pin it in `test/a_test.exs`"])}})

    person =
      note(%{
        "kind" => "needs_person",
        "evidence" => "test_integrity: test/a_test.exs changed, no implementation file"
      })

    {{:ok, :converged, loop}, script} =
      run_loop(root, ["c"], [
        %{note: person},
        %{write: %{"lib/a.ex" => "a"}},
        %{write: %{"lib/b.ex" => "b"}}
      ])

    [first, second | _] = ScriptedAgent.requests(script)
    assert second.resume == first.session
    assert second.prompt =~ "verification/FR-1389"
    assert Enum.all?(runs(loop), &(&1.state == :converged and is_nil(&1.ask)))
    assert Inbox.entries(root, []) == []
  end

  @tag scenario: "coding-loop/FR-780/S4"
  test "a wait on a task already on the branch resumes naming its commit", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: "## 1. Work\n\n- [x] 1.1 First\n- [ ] 2.1 Second\n"}})
    write!(root, "lib/one.ex", "defmodule One do\nend\n")
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "c: task 1.1\n\nChange: c\nTask: 1.1"])
    short = root |> git!(["rev-parse", "HEAD"]) |> String.trim() |> String.slice(0, 7)

    wait = note(%{"kind" => "waits_on_task", "on" => "1.1", "evidence" => "no commit of 1.1"})

    {{:ok, :converged, loop}, script} =
      run_loop(root, ["c"], [%{note: wait}, %{write: %{"lib/a.ex" => "a"}}])

    [_first, second] = ScriptedAgent.requests(script)
    assert second.prompt =~ "task 1.1 is on this branch at #{short}"
    assert Enum.filter(events(loop, "verdict"), &(&1.data["verdict"] == "held")) == []
    assert [%{task: "2.1", state: :converged}] = runs(loop)
  end

  @tag scenario: "coding-loop/FR-780/S4"
  test "a wait on its own change's task committed only on an unlanded loop branch asks",
       %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: "## 1. Work\n\n- [x] 1.1 First\n- [ ] 2.1 Second\n"}})
    git!(root, ["checkout", "-q", "-b", "loop/c/other"])
    git!(root, ["commit", "-q", "--allow-empty", "-m", "c: task 1.1\n\nChange: c\nTask: 1.1"])
    git!(root, ["checkout", "-q", "main"])

    wait = note(%{"kind" => "waits_on_task", "on" => "1.1", "evidence" => "no commit of 1.1"})

    {{:ok, :waiting, loop}, script} = run_loop(root, ["c"], [%{note: wait}])

    assert [_] = ScriptedAgent.requests(script)
    [run] = runs(loop)
    assert {run.task, run.state} == {"2.1", :waiting}
    assert run.ask =~ "task 1.1 of c is committed"
    assert run.ask =~ "only on loop/c/other"
    assert Enum.filter(events(loop, "verdict"), &(&1.data["verdict"] == "held")) == []
  end
end
