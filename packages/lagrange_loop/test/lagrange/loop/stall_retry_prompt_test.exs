defmodule Lagrange.Loop.StallRetryPromptTest do
  # protects: coding-loop/FR-477 the retried loop's first turn on the
  # stalled task carries the stall's finding, and no later turn or other
  # task does.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Store.{Event, Loop}
  alias Lagrange.Loop.Worktree

  @one %{"c" => planned("status: approved\n", %{tasks: tasks(["1.1 First", "2.1 Second"])})}
  @finding "gate red: shard consolidation race"

  # Loop L of `c` stalled on task 1.1 with `@finding` at the current head.
  defp stalled!(root) do
    commit = git!(root, ["rev-parse", "HEAD"])

    loop =
      Ash.create!(
        Loop,
        %{repo_root: root, changes: ["c"], base: "main", kind: "code", commit: commit},
        action: :start
      )

    Ash.create!(
      Event,
      %{
        loop_id: loop.id,
        repo_root: root,
        change: "c",
        kind: "verdict",
        data: %{"task" => "1.1", "verdict" => "stalled", "reason" => @finding, "base" => commit}
      },
      action: :record
    )

    Ash.update!(loop, %{outcome: :stalled}, action: :finish)
  end

  defp move_main!(root) do
    write!(root, "lib/fix.ex", "fix")
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "move main"])
    git!(root, ["rev-parse", "HEAD"])
  end

  # Ticks past the cool-down and returns the start's options.
  defp retry!(root, loop) do
    [event] = events(loop, "verdict")
    assert tick(root, now: DateTime.add(event.inserted_at, 40 * 60)).start == [["c"]]
    assert_received {:started, "code", ["c"], opts}
    opts
  end

  defp sections(prompt), do: length(String.split(prompt, "## Earlier stall")) - 1

  @tag scenario: "coding-loop/FR-477/S1"
  test "the first turn on the stalled task carries the finding, later turns none",
       %{dir: dir} do
    root = repo!(dir, @one)
    a = git!(root, ["rev-parse", "HEAD"])
    loop = stalled!(root)
    branch = Worktree.branch("c", String.slice(loop.id, 0, 8))
    git!(root, ["branch", branch, a])
    b = move_main!(root)
    opts = retry!(root, loop)
    assert opts[:from] == %{"c" => branch}

    # A loop unit reads the stall back from its start event.
    [started] = events(opts[:loop], "watch_started")
    assert started.data["stalled"]["c"]["finding"] == @finding

    {{:ok, :converged, _}, script} =
      run_loop(
        root,
        ["c"],
        [
          %{write: %{"lib/a.ex" => "RED"}},
          %{write: %{"lib/a.ex" => "a"}},
          %{write: %{"lib/b.ex" => "b"}}
        ],
        Keyword.take(opts, [:loop, :from, :stalled, :base])
      )

    [first, repair, second_task] = ScriptedAgent.requests(script)
    assert sections(first.prompt) == 1
    [_, section] = String.split(first.prompt, "## Earlier stall")
    assert section =~ String.slice(loop.id, 0, 8)
    assert section =~ "1.1"
    assert section =~ @finding
    assert section =~ "from #{String.slice(a, 0, 8)} to #{String.slice(b, 0, 8)}"
    assert sections(repair.prompt) == 0
    assert second_task.prompt =~ "2.1"
    assert sections(second_task.prompt) == 0
  end

  @tag scenario: "coding-loop/FR-477/S2"
  test "with the stalled branch gone the loop starts from the base and still carries it",
       %{dir: dir} do
    root = repo!(dir, @one)
    loop = stalled!(root)
    move_main!(root)
    opts = retry!(root, loop)
    assert opts[:from] == nil

    {{:ok, :converged, _}, script} =
      run_loop(
        root,
        ["c"],
        [%{write: %{"lib/a.ex" => "a"}}, %{write: %{"lib/b.ex" => "b"}}],
        Keyword.take(opts, [:loop, :from, :stalled, :base])
      )

    [first | _] = ScriptedAgent.requests(script)
    assert sections(first.prompt) == 1
    assert first.prompt =~ @finding
  end
end
