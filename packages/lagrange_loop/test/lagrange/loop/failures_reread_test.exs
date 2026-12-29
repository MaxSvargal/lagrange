defmodule Lagrange.Loop.FailuresRereadTest do
  # protects: a loop whose runs were only withdrawn because their hold is
  # read again starts again and asks for no edit, and a real failure beside
  # such a run stays one on merits.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Blocked, Failures, Inbox, Worktree}
  alias Lagrange.Loop.Store.{Event, Loop, TaskRun}

  setup %{dir: dir} do
    root =
      repo!(dir, %{
        "c" => planned("status: approved\n", %{tasks: tasks(["1.1 First", "1.2 Second"])})
      })

    commit = git!(root, ["rev-parse", "HEAD"])

    loop =
      Ash.create!(
        Loop,
        %{repo_root: root, changes: ["c"], base: "main", kind: "code", commit: commit},
        action: :start
      )

    git!(root, ["branch", branch(loop), commit])
    {:ok, root: root, loop: loop}
  end

  defp branch(loop), do: Worktree.branch("c", String.slice(loop.id, 0, 8))

  defp run!(root, loop, task, events) do
    run =
      Ash.create!(
        TaskRun,
        %{loop_id: loop.id, repo_root: root, change: "c", task: task, branch: branch(loop)},
        action: :start
      )

    for {kind, data} <- events do
      Ash.create!(
        Event,
        %{
          loop_id: loop.id,
          task_run_id: run.id,
          repo_root: root,
          change: "c",
          task: task,
          kind: kind,
          data: Map.put(data, "task", task)
        },
        action: :record
      )
    end

    run
  end

  # A run held on a change, and the file its evidence cites moved since.
  defp reread!(root, loop) do
    held = %{"verdict" => "held", "hold" => "change:x", "evidence" => "lib/cited.ex:3 is absent"}
    run = run!(root, loop, "1.1", [{"verdict", held}])
    Ash.update!(run, %{}, action: :hold)
    Ash.update!(loop, %{outcome: :waiting}, action: :finish)
    write!(root, "lib/cited.ex", "moved")
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "move the cited file"])
    assert [%{id: id}] = Blocked.lift(root, git!(root, ["rev-parse", "HEAD"]))
    assert id == run.id
    run
  end

  # A failed loop with one run the runner, or a person, withdrew for `reason`.
  defp withdrawn!(root, loop, reason) do
    run = run!(root, loop, "1.1", [{"verdict", %{"verdict" => "blocked"}}])
    Inbox.withdraw_run(root, Ash.update!(run, %{ask: "which form?"}, action: :park), reason)
    Ash.update!(loop, %{outcome: :failed}, action: :finish)
  end

  # The open `failed` items once the failed loop's head is read and alerted.
  defp filed(root) do
    at = %{now: DateTime.utc_now(), health: []}
    heads = Failures.held(root, {"main", git!(root, ["rev-parse", "HEAD"])}, ["c"], at)
    assert Map.has_key?(heads, "c")
    Failures.alert(root, nil, heads)
    for i <- Inbox.items(root), i.kind == "failed", do: i.key
  end

  @tag scenario: "coding-loop/FR-12413/S1"
  test "a loop withdrawn for a new reading is transient and starts again", context do
    %{root: root, loop: loop} = context
    run = reread!(root, loop)

    assert Ash.get!(TaskRun, run.id).ask =~ "is read again: lib/cited.ex moved on the base"
    assert Ash.get!(Loop, loop.id).outcome == :failed
    assert loop |> events() |> Failures.class() == "transient"
    assert filed(root) == []
    assert tick(root).start == [["c"]]
  end

  @tag scenario: "coding-loop/FR-12413/S2"
  test "a run whose gate was red three times beside it keeps the loop on merits", context do
    %{root: root, loop: loop} = context
    red = {"check", %{"outcome" => "failed", "exit" => 1, "failing" => ["test"]}}
    stalled = {"verdict", %{"verdict" => "stalled", "reason" => "one finding failed three times"}}
    run = run!(root, loop, "1.2", [red, red, red, stalled])
    Ash.update!(run, %{ask: "one finding failed three times"}, action: :stall)
    reread!(root, loop)

    assert Ash.get!(Loop, loop.id).outcome == :failed
    assert loop |> events() |> Failures.class() == "merits"
    assert filed(root) == ["failed:c:merits"]
  end

  for {reason, scenario} <- [
        {"done on main at 1234567", "coding-loop/FR-12417/S1"},
        {"retried: a probe session was accepted", "coding-loop/FR-12417/S2"}
      ] do
    @tag scenario: scenario
    test "a loop whose run the runner withdrew as #{inspect(reason)} starts again", context do
      %{root: root, loop: loop} = context
      withdrawn!(root, loop, unquote(reason))

      assert loop |> events() |> Failures.class() == "transient"
      assert filed(root) == []
      assert tick(root).start == [["c"]]
    end
  end

  @tag scenario: "coding-loop/FR-12417/S3"
  test "a run withdrawn for any other reason keeps the loop on merits", context do
    %{root: root, loop: loop} = context
    withdrawn!(root, loop, "settled: the task cannot be built as written")

    assert loop |> events() |> Failures.class() == "merits"
    assert filed(root) == ["failed:c:merits"]
  end
end
