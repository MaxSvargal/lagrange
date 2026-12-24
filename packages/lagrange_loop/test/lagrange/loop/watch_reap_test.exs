# protects: coding-loop/FR-381 the watch returns a task run left running with no process behind it to waiting with its ask, or to failed without one, and leaves a live answer alone; coding-loop/FR-10329 an answer process counts as live only on its host and boot, or while its host holds a live key of the loop; coding-loop/FR-296 a person's answer whose process died is delivered once more
defmodule Lagrange.Loop.WatchReapTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Decide, Delivery, Runner}
  alias Lagrange.Loop.Store.{Event, Loop, TaskRun}

  @scr "openspec/changes/c/scr/001-why.md"

  defp dead_pid do
    {pid, 0} = System.cmd("sh", ["-c", "echo $$"])
    String.trim(pid)
  end

  defp mark(pid) do
    {started, 0} = System.cmd("ps", ["-o", "lstart=", "-p", System.pid()])
    {:ok, host} = :inet.gethostname()
    %{"pid" => pid, "started" => String.trim(started), "host" => to_string(host)}
  end

  defp ghost!(dir, mark, opts \\ []) do
    root = repo!(dir, %{"c" => %{tasks: tasks(["2.1 Edit `lib/a.ex`"])}})

    {{:ok, :waiting, loop}, script} =
      run_loop(root, ["c"], [
        %{write: %{"lib/a.ex" => "wip", @scr => "evidence"}},
        %{write: %{"lib/a.ex" => "a"}}
      ])

    [parked] = runs(loop)

    if by = opts[:decided_by],
      do:
        {:ok, :decided, _} =
          Decide.decide(root, {:run, parked.id}, "go on", person: by, surface: "cli")

    left_running!(root, parked, mark)
    {root, loop, script, parked}
  end

  # The answer process of `mark` resumed `run` and is what runs it.
  defp left_running!(root, run, mark) do
    Ash.create!(
      Event,
      %{
        loop_id: run.loop_id,
        task_run_id: run.id,
        repo_root: root,
        change: "c",
        task: run.task,
        kind: "answered",
        data: Map.merge(%{"task" => run.task, "answer" => "go on"}, mark)
      },
      action: :record
    )

    Ash.update!(Ash.get!(TaskRun, run.id), %{}, action: :resume)
  end

  @tag scenario: "coding-loop/FR-381/S1"
  test "a ghost whose answer process is gone waits again and can be answered", %{dir: dir} do
    {root, loop, script, parked} = ghost!(dir, mark(dead_pid()))

    tick(root)

    run = Ash.get!(TaskRun, parked.id)
    assert {run.state, run.ask, run.ref} == {:waiting, parked.ask, parked.ref}
    assert [%{task_run_id: id, data: data}] = events(loop, "reaped")
    assert id == parked.id
    assert data["to"] == "waiting"

    assert {:ok, :converged} =
             Runner.answer(root, String.slice(parked.id, 0, 8), "go on",
               agent: ScriptedAgent,
               agent_opts: [script: script],
               check: fn d, _, _, _ -> check(d) end
             )

    assert length(ScriptedAgent.requests(script)) == 2
  end

  test "an answer whose process died is delivered once more, then asked again", %{dir: dir} do
    {root, loop, _script, parked} = ghost!(dir, mark(dead_pid()), decided_by: "ann")

    tick(root)

    assert_received {:started, "deliver", ["c"], _}
    assert [{%{id: id, state: :waiting}, %{decision: "go on"}}] = Delivery.recorded(root)
    assert id == parked.id

    left_running!(root, parked, mark(dead_pid()))
    tick(root)

    refute_received {:started, "deliver", _, _}
    assert Delivery.recorded(root) == []
    run = Ash.get!(TaskRun, parked.id)
    assert {run.state, run.ask} == {:waiting, parked.ask}
    assert length(events(loop, "reaped")) == 2
  end

  @tag scenario: "coding-loop/FR-381/S2"
  test "a run whose answer process lives is left running", %{dir: dir} do
    {root, loop, _script, parked} = ghost!(dir, mark(System.pid()))

    tick(root)

    assert Ash.get!(TaskRun, parked.id).state == :running
    assert events(loop, "reaped") == []
  end

  @tag scenario: "coding-loop/FR-381/S3"
  test "a running run with no ask under a loop whose owner is gone fails", %{dir: dir} do
    root = repo!(dir, %{})

    loop =
      Ash.create!(
        Loop,
        %{repo_root: root, changes: ["c"], base: "main", kind: "code", owner: dead_pid()},
        action: :start
      )

    run =
      Ash.create!(
        TaskRun,
        %{loop_id: loop.id, repo_root: root, change: "c", task: "1.1", branch: "loop/c/x"},
        action: :start
      )

    Ash.update!(loop, %{outcome: :failed}, action: :finish)

    tick(root)

    assert Ash.get!(TaskRun, run.id).state == :failed
    assert [%{task_run_id: id, data: %{"to" => "failed"}}] = events(loop, "reaped")
    assert id == run.id
  end

  @tag scenario: "coding-loop/FR-10329/S1"
  test "a run answered on another host that holds no key of its loop is reaped", %{dir: dir} do
    {root, loop, _script, parked} = ghost!(dir, Map.put(mark(System.pid()), "host", "gone-host"))

    tick(root)

    assert Ash.get!(TaskRun, parked.id).state == :waiting
    assert [%{data: %{"reason" => reason}}] = events(loop, "reaped")
    assert reason =~ "gone-host"
  end

  @tag scenario: "coding-loop/FR-10329/S2"
  test "a run answered before this host restarted is reaped though its pid lives", %{dir: dir} do
    {root, loop, _script, parked} = ghost!(dir, Map.put(mark(System.pid()), "boot", "old-boot"))

    tick(root)

    assert Ash.get!(TaskRun, parked.id).state == :waiting
    assert [%{data: %{"reason" => reason}}] = events(loop, "reaped")
    assert reason =~ "restarted"
  end
end
