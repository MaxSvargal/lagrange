# protects: coding-loop/FR-469 under a standing setting the loop splits an overflow by a planner turn the plan check accepts, and a kept diff whose tasks.md conflicts with the split commit goes on with the split's tasks.md, and coding-loop/FR-12441 a continued overflow keeps the committed side of a conflict
defmodule Lagrange.Loop.StandingSplitTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Git

  @progress "openspec/changes/c/tasks.md"
  @setting "[session_tokens: 220_000, soft_share: 0.8, task_share: 0.25, standing: [overflow: :split]]"
  @ask "overflow: choose continue, split or rewrite for task 1.1 (no estimate of the rest)"

  setup %{dir: dir} do
    stream = Path.join([dir, "verdicts", "stream.jsonl"])
    File.mkdir_p!(Path.dirname(stream))
    {:ok, stream: stream}
  end

  defp root!(dir, config \\ @setting, radius \\ "coupled"),
    do:
      repo!(
        dir,
        %{
          "c" => %{
            tasks: tasks(["1.1 Build the lot", "1.2 Then {tokens: 1000}"]),
            radius: radius
          }
        },
        config: config
      )

  defp overflow(id) do
    %{
      write: %{"lib/a.ex" => "wip #{id}"},
      calls: [100_000, 180_000, 181_000],
      soft_note: %{
        "partial" => true,
        "done" => "half of #{id}",
        "not_done" => "the other half",
        "fragile" => "nothing",
        "next" => "write the rest"
      }
    }
  end

  # A planner that writes `lines` under task `parent`'s line, and `writes`.
  defp planner(parent, lines, writes \\ %{}) do
    %{
      write: writes,
      run: fn request ->
        path = Path.join(request.cwd, @progress)
        body = path |> File.read!() |> String.split("\n")
        at = Enum.find_index(body, &String.contains?(&1, "] #{parent} "))
        {before, rest} = Enum.split(body, at + 1)
        File.write!(path, Enum.join(before ++ lines ++ rest, "\n"))
      end
    }
  end

  defp sub(id, tokens), do: "  - [ ] #{id} Write part #{id}. Verify its test. {tokens: #{tokens}}"

  defp planner_prompts(script),
    do: for(r <- ScriptedAgent.requests(script), r.prompt =~ "Role: planner", do: r)

  defp branch(loop), do: "loop/c/#{String.slice(loop.id, 0, 8)}"

  defp rows(stream),
    do: stream |> File.read!() |> String.split("\n", trim: true) |> Enum.map(&JSON.decode!/1)

  defp split_loop(dir) do
    test = self()
    root = root!(dir)

    {{:ok, outcome, loop}, script} =
      run_loop(root, ["c"], [
        overflow("1.1"),
        planner("1.1", [sub("1.1.1", 30_000), sub("1.1.2", 25_000)]),
        %{
          run: fn request ->
            send(test, {:first_tree, File.read(Path.join(request.cwd, "lib/a.ex"))})
          end,
          write: %{"lib/b.ex" => "b"}
        },
        %{write: %{"lib/c.ex" => "c"}},
        %{write: %{"lib/d.ex" => "d"}}
      ])

    {root, outcome, loop, script}
  end

  @tag scenario: "coding-loop/FR-469/S1"
  test "an overflow with no estimate splits by itself", %{dir: dir, stream: stream} do
    {root, :converged, loop, script} = split_loop(dir)

    refute Enum.any?(runs(loop), &(&1.state == :waiting))
    refute Enum.any?(rows(stream), &(&1["row"] == "ask"))

    [_coder, planner | _] = ScriptedAgent.requests(script)
    assert planner.prompt =~ "Role: planner"
    assert planner.prompt =~ "numbered from 1.1.1"

    log = git!(root, ["log", "--reverse", "--format=%s", "main..#{branch(loop)}"])
    assert "c: split task 1.1 into 1.1.1, 1.1.2" in String.split(log, "\n")

    split = git!(root, ["log", "--format=%H", "--grep=split task 1.1", branch(loop)])
    assert git!(root, ["show", "--name-only", "--format=", split]) == @progress

    assert [%{data: overflow}] = events(loop, "overflow")
    assert overflow["outcome"] == "split"
    assert overflow["decided_by"] == "standing"
    assert overflow["rest_tokens"] == 55_000
    assert overflow["subtasks"] == ["1.1.1", "1.1.2"]

    assert [row] = Enum.filter(rows(stream), &(&1["row"] == "standing_decided"))
    assert row["setting"] == "overflow"
    assert row["decision"] == "split"
    assert row["task"] == "1.1"
    assert row["subtasks"] == ["1.1.1", "1.1.2"]
    assert row["estimate"] == 55_000

    assert_received {:first_tree, {:ok, "wip 1.1"}}
  end

  @tag scenario: "coding-loop/FR-469/S2"
  test "the task closes with its last subtask", %{dir: dir} do
    {root, :converged, loop, _script} = split_loop(dir)

    started = Enum.map(events(loop, "task_started"), & &1.data["task"])
    assert started == ["1.1", "1.1.1", "1.1.2", "1.2"]

    tasks = git!(root, ["show", "#{branch(loop)}:#{@progress}"])
    assert tasks =~ "- [x] 1.1 Build the lot"
    assert tasks =~ "- [x] 1.1.1 Write part 1.1.1"
    assert tasks =~ "- [x] 1.1.2 Write part 1.1.2"
    assert tasks =~ "- [x] 1.2 Then"

    lines = String.split(tasks, "\n")
    at = Enum.find_index(lines, &(&1 =~ "1.1 Build the lot"))
    assert Enum.at(lines, at + 1) =~ "1.1.1"
    assert Enum.at(lines, at + 2) =~ "1.1.2"
  end

  # 178 on 2026-12-19: ten `crashed` events, a MatchError on the kept diff's cherry-pick
  # conflicting in tasks.md with the split commit.
  @tag scenario: "coding-loop/FR-469/S1"
  test "a kept diff whose tasks.md conflicts with the split goes on with the split's tasks.md",
       %{dir: dir} do
    test = self()
    root = root!(dir)

    edit_tasks = fn request ->
      path = Path.join(request.cwd, @progress)
      File.write!(path, String.replace(File.read!(path), "1.2 Then", "1.2 Then, once 1.1 is in"))
    end

    {{:ok, :converged, loop}, _script} =
      run_loop(root, ["c"], [
        Map.put(overflow("1.1"), :run, edit_tasks),
        planner("1.1", [sub("1.1.1", 30_000), sub("1.1.2", 25_000)]),
        %{
          run: fn request ->
            send(test, {:first_tree, File.read(Path.join(request.cwd, "lib/a.ex"))})
          end,
          write: %{"lib/b.ex" => "b"}
        },
        %{write: %{"lib/c.ex" => "c"}},
        %{write: %{"lib/d.ex" => "d"}}
      ])

    assert_received {:first_tree, {:ok, "wip 1.1"}}
    assert [%{data: conflict}] = events(loop, "split_kept_conflict")
    assert conflict["paths"] == [@progress]
    assert conflict["task"] == "1.1"
    refute Enum.any?(events(loop, "crashed"))

    started = Enum.map(events(loop, "task_started"), & &1.data["task"])
    assert started == ["1.1", "1.1.1", "1.1.2", "1.2"]
  end

  @tag scenario: "coding-loop/FR-469/S3"
  test "a split the plan check refuses keeps the ask", %{dir: dir, stream: stream} do
    root = root!(dir)

    {{:ok, :waiting, loop}, script} =
      run_loop(root, ["c"], [
        overflow("1.1"),
        planner("1.1", [sub("1.1.1", 90_000)]),
        %{write: %{"lib/d.ex" => "d"}}
      ])

    refute Enum.any?(subjects(root, branch(loop)), &(&1 =~ "split"))
    refute git!(root, ["show", "#{branch(loop)}:#{@progress}"]) =~ "1.1.1"

    run = Enum.find(runs(loop), &(&1.task == "1.1"))
    assert run.state == :waiting
    assert String.starts_with?(run.ask, @ask <> "; split by standing setting failed: ")
    assert run.ask =~ "90000"
    assert run.ask =~ "55000"

    assert [%{data: %{"outcome" => "choose"}}] = events(loop, "overflow")
    refute Enum.any?(rows(stream), &(&1["row"] == "standing_decided"))
    assert length(ScriptedAgent.requests(script)) == 3
  end

  # 178 on 2026-12-27, 28 and 29: every split of a repair of main crashed its loop, a MatchError
  # on a commit whose hook had to compile the product first and outran its bound.
  @tag scenario: "coding-loop/FR-469/S3"
  test "a split whose commit is refused keeps the ask and the kept diff", %{dir: dir} do
    root = root!(dir)
    hook = Path.join(root, ".git/hooks/commit-msg")
    File.mkdir_p!(Path.dirname(hook))
    File.write!(hook, "#!/bin/sh\n! grep -q 'split task' \"$1\" || { echo no slot; exit 1; }\n")
    File.chmod!(hook, 0o755)

    {{:ok, :waiting, loop}, _script} =
      run_loop(root, ["c"], [
        overflow("1.1"),
        planner("1.1", [sub("1.1.1", 30_000), sub("1.1.2", 25_000)]),
        %{write: %{"lib/d.ex" => "d"}}
      ])

    refute Enum.any?(events(loop, "crashed"))
    refute git!(root, ["show", "#{branch(loop)}:#{@progress}"]) =~ "1.1.1"

    run = Enum.find(runs(loop), &(&1.task == "1.1"))
    assert run.state == :waiting
    assert run.ask =~ "split by standing setting failed: the split's commit was refused: no slot"
    assert git!(root, ["show", "#{run.ref}:lib/a.ex"]) == "wip 1.1"
  end

  @tag scenario: "coding-loop/FR-469/S4"
  test "a planner that edits another file keeps the ask", %{dir: dir} do
    root = root!(dir)

    {{:ok, :waiting, loop}, _script} =
      run_loop(root, ["c"], [
        overflow("1.1"),
        planner("1.1", [sub("1.1.1", 30_000)], %{"lib/a.ex" => "planner"}),
        %{write: %{"lib/d.ex" => "d"}}
      ])

    refute Enum.any?(subjects(root, branch(loop)), &(&1 =~ "split"))

    run = Enum.find(runs(loop), &(&1.task == "1.1"))
    assert run.state == :waiting
    assert String.starts_with?(run.ask, @ask <> "; split by standing setting failed: ")
    assert run.ask =~ "lib/a.ex"
    assert git!(root, ["show", "#{run.ref}:lib/a.ex"]) == "wip 1.1"

    wt = worktree(loop)
    assert Git.changed(wt) == []
    refute File.exists?(Path.join(wt, "lib/a.ex"))
  end

  @tag scenario: "coding-loop/FR-469/S5"
  test "a subtask past the depth keeps the ask", %{dir: dir} do
    root =
      root!(dir, String.replace(@setting, "overflow: :split", "overflow: :split, split_depth: 2"))

    {{:ok, :waiting, loop}, script} =
      run_loop(root, ["c"], [
        overflow("1.1"),
        planner("1.1", [sub("1.1.1", 30_000)]),
        overflow("1.1.1"),
        planner("1.1.1", [sub("1.1.1.1", 30_000)]),
        overflow("1.1.1.1"),
        %{write: %{"lib/d.ex" => "d"}}
      ])

    assert length(planner_prompts(script)) == 2

    planners = Enum.filter(events(loop, "turn"), &(&1.data["role"] == "planner"))
    assert Enum.map(planners, & &1.data["task"]) == ["1.1", "1.1.1"]

    run = Enum.find(runs(loop), &(&1.task == "1.1.1.1"))
    assert run.state == :waiting

    assert String.starts_with?(
             run.ask,
             "overflow: choose continue, split or rewrite for task 1.1.1.1 (no estimate of the rest)"
           )

    assert run.ask =~ "split_depth 2"
  end

  @tag scenario: "coding-loop/FR-469/S6"
  test "a reserved radius and an unset setting keep the ask", %{dir: dir} do
    critical = root!(Path.join(dir, "critical"), @setting, "critical")

    unset =
      root!(
        Path.join(dir, "unset"),
        "[session_tokens: 220_000, soft_share: 0.8, task_share: 0.25]"
      )

    for root <- [critical, unset] do
      {{:ok, :waiting, loop}, script} =
        run_loop(root, ["c"], [overflow("1.1"), %{write: %{"lib/d.ex" => "d"}}])

      assert planner_prompts(script) == []
      refute Enum.any?(events(loop, "turn"), &(&1.data["role"] == "planner"))

      run = Enum.find(runs(loop), &(&1.task == "1.1"))
      assert run.state == :waiting
      assert run.ask == @ask
      assert [%{data: %{"outcome" => "choose"}}] = events(loop, "overflow")
    end
  end

  @tag scenario: "coding-loop/FR-12441/S1"
  test "a continued overflow whose tasks.md conflicts with its stable part goes on", %{dir: dir} do
    root = root!(dir)
    test = self()
    line = "  - [ ] 1.1.9 A line of the turn. {tokens: 1000}"

    first =
      overflow("1.1")
      |> Map.put(:write, %{"lib/a.ex" => "wip 1.1", "lib/s.ex" => "stable"})
      |> Map.update!(
        :soft_note,
        &Map.merge(&1, %{"stable_files" => ["lib/s.ex"], "rest_tokens" => 10})
      )
      |> Map.put(:run, planner("1.1", [line]).run)

    second = %{
      run: fn request ->
        read = &File.read!(Path.join(request.cwd, &1))
        send(test, {:tree, read.("lib/a.ex"), read.(@progress)})
      end,
      write: %{"lib/b.ex" => "b"}
    }

    {{:ok, _outcome, loop}, _script} =
      run_loop(root, ["c"], [first, second, %{write: %{"lib/c.ex" => "c"}}, %{}, %{}])

    refute Enum.any?(events(loop, "crashed"))
    assert [%{data: %{"outcome" => "continue", "stable" => %{}}} | _] = events(loop, "overflow")
    assert_received {:tree, "wip 1.1", progress}
    assert progress =~ "Stable part: `lib/s.ex`"
    refute progress =~ "<<<<<<<"
    assert [%{data: %{"paths" => [@progress]}}] = events(loop, "split_kept_conflict")
  end
end
