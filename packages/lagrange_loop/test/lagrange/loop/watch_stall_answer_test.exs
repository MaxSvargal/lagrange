defmodule Lagrange.Loop.WatchStallAnswerTest do
  # protects: coding-loop/FR-2152 a stalled change goes on by itself once its
  # stall is answered, the answer first in the coder's prompt, and its item closes.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Decide, Worktree}
  alias Lagrange.Loop.Store.{Event, Item, Loop, TaskRun}

  @finding "gate red: shard consolidation race"
  @answer "use the cached fixture"
  @one %{"c" => planned("status: approved\n", %{tasks: tasks(["1.1 First", "2.1 Second"])})}

  # A loop of `c`, `loop` or a new one, that stalled on task 1.1 at the head.
  defp stalled!(root, loop \\ nil) do
    commit = git!(root, ["rev-parse", "HEAD"])

    loop =
      loop ||
        Ash.create!(
          Loop,
          %{repo_root: root, changes: ["c"], base: "main", kind: "code", commit: commit},
          action: :start
        )

    branch = Worktree.branch("c", String.slice(loop.id, 0, 8))
    git!(root, ["branch", "-f", branch, commit])

    run =
      TaskRun
      |> Ash.create!(
        %{loop_id: loop.id, repo_root: root, change: "c", task: "1.1", branch: branch},
        action: :start
      )
      |> Ash.update!(%{}, action: :stall)

    Ash.create!(
      Event,
      %{
        loop_id: loop.id,
        task_run_id: run.id,
        repo_root: root,
        change: "c",
        kind: "verdict",
        data: %{"task" => "1.1", "verdict" => "stalled", "reason" => @finding, "base" => commit}
      },
      action: :record
    )

    {Ash.update!(loop, %{outcome: :stalled}, action: :finish), run}
  end

  defp move_main!(root) do
    write!(root, "lib/fix.ex", "fix #{System.unique_integer([:positive])}")
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "move main"])
  end

  defp later(minutes), do: DateTime.add(DateTime.utc_now(), minutes * 60)

  defp answer!(root, run),
    do: assert({:ok, :decided, :restart} = Decide.decide(root, {:run, run.id}, @answer))

  defp open_items,
    do: Item |> Ash.read!() |> Enum.filter(&(&1.kind == "stalled" and is_nil(&1.closed_at)))

  # A change that stalled past its retries, whose final item is answered.
  defp final!(root) do
    [_, _, {loop, run}] =
      for _ <- 1..3 do
        move_main!(root)
        stalled!(root)
      end

    assert tick(root, now: later(40)).start == []
    assert [%{key: "stalled:" <> _}] = open_items()
    answer!(root, run)
    {loop, run}
  end

  @tag scenario: "coding-loop/FR-2152/S1"
  test "the answer opens the restarted loop and its item closes", %{dir: dir} do
    root = repo!(dir, @one)
    {loop, _run} = final!(root)

    assert tick(root, now: later(1)).start == [["c"]]
    assert_received {:started, "code", ["c"], opts}
    assert opts[:from] == %{"c" => Worktree.branch("c", String.slice(loop.id, 0, 8))}
    assert open_items() == []

    {{:ok, :converged, _}, script} =
      run_loop(
        root,
        ["c"],
        [%{write: %{"lib/a.ex" => "a"}}, %{write: %{"lib/b.ex" => "b"}}],
        Keyword.take(opts, [:loop, :from, :stalled, :base])
      )

    [first, second] = ScriptedAgent.requests(script)
    [_, section] = String.split(first.prompt, "## Answer to the stall")
    assert section =~ @answer
    assert section =~ @finding
    refute second.prompt =~ @answer
  end

  @tag scenario: "coding-loop/FR-2152/S2"
  test "a stall after the answered restart counts from one", %{dir: dir} do
    root = repo!(dir, @one)
    stalled!(root)
    move_main!(root)
    {_loop, run} = stalled!(root)
    answer!(root, run)
    assert tick(root, now: later(1)).start == [["c"]]
    assert_received {:started, "code", ["c"], opts}
    stalled!(root, opts[:loop])
    move_main!(root)

    assert tick(root, now: later(40)).start == [["c"]]
    assert_received {:started, "code", ["c"], opts}
    [started] = events(opts[:loop], "watch_started")
    assert started.data["retry"] == %{"c" => 1}
    assert open_items() == []
  end

  @tag scenario: "coding-loop/FR-2152/S3"
  test "an answer whose change is no longer approved starts nothing and closes", %{dir: dir} do
    root = repo!(dir, @one)
    {_loop, run} = stalled!(root)
    answer!(root, run)
    path = "openspec/changes/c/.openspec.yaml"

    write!(
      root,
      path,
      root |> Path.join(path) |> File.read!() |> String.replace("approved", "draft")
    )

    git!(root, ["commit", "-qam", "withdraw the approval"])

    assert tick(root, now: later(40)).start == []
    refute_received {:started, _, _, _}
    assert open_items() == []

    assert [%{data: %{"closed" => "c is draft, not approved"}}] =
             Ash.read!(Item) |> Enum.filter(& &1.decision)
  end
end
