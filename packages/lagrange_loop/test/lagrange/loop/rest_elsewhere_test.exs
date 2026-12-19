# protects: coding-loop/FR-10298 a change whose rest waits elsewhere moves it to a follow-up and archives
# protects: coding-loop/FR-10299 status names each archive-ready change and why it is not archived
defmodule Lagrange.Loop.RestElsewhereTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Followup, Status}
  alias Lagrange.Loop.Store.{Event, Loop, LoopMove, TaskRun}

  @req "x/FR-#{300 + 3}"
  @spec_text """
  ## ADDED Requirements

  ### Requirement: `#{@req}` - a level

  The app SHALL keep a level.

  #### Scenario: kept {##{@req}/S1}
  - **WHEN** an item is saved
  - **THEN** its level is kept
  """

  @keyed """
  defmodule CTest do
    use ExUnit.Case

    @tag scenario: "#{@req}/S1"
    test "kept", do: assert(true)
  end
  """

  defp fixture(dir) do
    text =
      tasks(["1.1 Edit `lib/c1.ex` {tokens: 1000}", "1.2 Edit `lib/c2.ex` {tokens: 1000}"])
      |> String.replace("- [ ] 1.1", "- [x] 1.1")

    change = planned("status: approved\n", %{tasks: text, spec: @spec_text})

    repo!(dir, %{"c" => change},
      config: "[models: [coder: \"opus\", fallback: \"sonnet\"], finish_repairs: 0]",
      files: %{"lib/c1.ex" => "ok\n", "test/c_test.exs" => @keyed}
    )
  end

  defp held!(root, task, on) do
    loop = parked_loop!(root, "c")

    run =
      TaskRun
      |> Ash.create!(
        %{loop_id: loop.id, repo_root: root, change: "c", task: task, branch: "loop/c/x"},
        action: :start
      )
      |> Ash.update!(%{ask: nil}, action: :park)

    Ash.create!(
      Event,
      %{
        loop_id: loop.id,
        task_run_id: run.id,
        repo_root: root,
        change: "c",
        task: task,
        kind: "verdict",
        data: %{"task" => task, "verdict" => "held", "hold" => "change:#{on}"}
      },
      action: :record
    )

    {loop, run}
  end

  @tag scenario: "coding-loop/FR-10298/S1"
  test "coding-loop/FR-10298/S1 a task held on another change moves to a follow-up and the change archives",
       %{dir: dir} do
    root = fixture(dir)
    {loop, run} = held!(root, "1.2", "d")
    from = String.slice(loop.id, 0, 8)
    git!(root, ["branch", "loop/c/#{from}", "main"])
    LoopMove.finish(Ash.get!(Loop, loop.id), :stopped)

    {{:ok, _outcome, ran}, _script} =
      run_loop(root, ["c"], [], review: [verdict("pass")], from: from)

    assert [%{data: %{"draft" => "c-followup", "tasks" => ["1.2"], "holders" => ["d"]}}] =
             events(ran, "followup")

    assert [_] = events(ran, "archived")
    archived = hd(Path.wildcard(Path.join(root, "openspec/changes/archive/*-c")))
    refute File.read!(Path.join(archived, "tasks.md")) =~ "1.2"

    followup = Path.join(root, "openspec/changes/c-followup")
    assert File.read!(Path.join(followup, "tasks.md")) =~ "- [ ] 1.2 Edit `lib/c2.ex`"
    meta = File.read!(Path.join(followup, ".openspec.yaml"))
    assert meta =~ "status: draft"
    assert meta =~ "depends_on: [d]"
    assert Ash.get!(TaskRun, run.id).ask =~ "moved to c-followup"
  end

  defp task(id, box, markers \\ %{}),
    do: %{id: id, box: box, markers: markers, line: 1, text: ""}

  @tag scenario: "coding-loop/FR-10298/S2"
  test "coding-loop/FR-10298/S2 only a change whose every open task waits elsewhere moves its rest" do
    later = %{"later" => "v3"}

    for {tasks, held, moved} <- [
          {[task("1.1", :ticked), task("1.2", :open)], ["1.2"], ["1.2"]},
          {[task("1.1", :ticked), task("1.2", :open), task("1.3", :open, later)], ["1.2"],
           ["1.2"]},
          {[task("1.1", :ticked), task("1.2", :open), task("1.3", :open)], ["1.2"], []},
          {[task("1.1", :open), task("1.2", :open)], ["1.1", "1.2"], []},
          {[task("1.1", :ticked), task("1.2", :open, later)], [], []}
        ] do
      assert Enum.map(Followup.rest(tasks, held), & &1.id) == moved,
             "#{inspect(tasks)} held #{inspect(held)}"
    end
  end

  @tag scenario: "coding-loop/FR-10299/S1"
  test "coding-loop/FR-10299/S1 status names each archive-ready change with why it is not archived",
       %{dir: dir} do
    root = fixture(dir)

    assert Status.archive_ready_lines(root) == []

    {loop, _run} = held!(root, "1.2", "d")
    assert ["  c: no finish has run" <> _] = Status.archive_ready_lines(root)

    Ash.create!(
      Event,
      %{
        loop_id: loop.id,
        repo_root: root,
        change: "c",
        kind: "finish_parked",
        data: %{
          "reason" =>
            "every task is ticked, but the change cannot be archived: SCR x.md is undecided"
        }
      },
      action: :record
    )

    assert ["  c: finish_parked: every task is ticked, but" <> rest] =
             Status.archive_ready_lines(root)

    assert rest =~ "SCR x.md is undecided"
    assert Status.report(root) =~ "Archive-ready:\n  c: finish_parked"
  end
end
