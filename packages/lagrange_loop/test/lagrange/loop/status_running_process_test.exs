# protects: coding-loop/FR-674 status shows, next to each running task run, the unit and pid that run it, whether that process is alive as the reaper judges it, and the time since the run's last event
defmodule Lagrange.Loop.StatusRunningProcessTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{HostProfile, Status}
  alias Lagrange.Loop.Store.Event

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

  # A run parked by its loop, then resumed by an answer whose process `mark` names.
  defp resumed!(dir, mark) do
    root = repo!(dir, %{"c" => %{tasks: tasks(["2.1 Edit `lib/a.ex`"])}})

    {{:ok, :waiting, loop}, _script} =
      run_loop(root, ["c"], [
        %{write: %{"lib/a.ex" => "wip", @scr => "evidence"}},
        %{write: %{"lib/a.ex" => "a"}}
      ])

    [parked] = runs(loop)

    Ash.create!(
      Event,
      %{
        loop_id: loop.id,
        task_run_id: parked.id,
        repo_root: root,
        change: "c",
        task: parked.task,
        kind: "answered",
        data: Map.merge(%{"task" => parked.task, "answer" => "go on"}, mark)
      },
      action: :record
    )

    Ash.update!(parked, %{}, action: :resume)
    {root, parked}
  end

  defp line(root, run) do
    root
    |> Status.report()
    |> String.split("\n")
    |> Enum.find(&String.starts_with?(&1, "    run #{String.slice(run.id, 0, 8)} "))
  end

  defp json_run(root, run) do
    Enum.find(Status.json(root, HostProfile.load!(root))["runs"], &(&1["id"] == run.id))
  end

  @tag scenario: "coding-loop/FR-674/S1"
  test "a run whose answer process lives shows its unit, pid, alive and last event", %{dir: dir} do
    mark = Map.put(mark(System.pid()), "unit", "lagrange-answer-abc-1121-1300")
    {root, run} = resumed!(dir, mark)

    assert line(root, run) =~
             ~r/: running .*\(unit lagrange-answer-abc-1121-1300, pid #{System.pid()}, alive, last event \d+s ago\)$/

    assert %{
             "unit" => "lagrange-answer-abc-1121-1300",
             "pid" => pid,
             "alive" => true,
             "last_event_s" => age
           } = json_run(root, run)["process"]

    assert pid == System.pid()
    assert is_integer(age) and age >= 0
  end

  @tag scenario: "coding-loop/FR-674/S2"
  test "a run whose answer process is gone shows it not alive", %{dir: dir} do
    pid = dead_pid()
    {root, run} = resumed!(dir, mark(pid))

    assert line(root, run) =~ ~r/\(unit none, pid #{pid}, not alive, last event \d+s ago\)$/
    assert %{"pid" => ^pid, "alive" => false, "unit" => nil} = json_run(root, run)["process"]
  end

  @tag scenario: "coding-loop/FR-674/S3"
  test "a run that is not running shows no process", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["2.1 Edit `lib/a.ex`"])}})

    {{:ok, :waiting, loop}, _} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "wip", @scr => "evidence"}}])

    [parked] = runs(loop)
    refute line(root, parked) =~ "(unit"
    assert json_run(root, parked)["process"] == nil
  end
end
