defmodule Lagrange.Loop.HandoffTest do
  # protects: each session starts from a handoff built from files and git,
  # tasks are committed and ticked at the boundary, a parked task's diff is
  # kept under its run's ref, and one role keeps one prefix.
  use Lagrange.Loop.Case, async: false

  alias Lagrange.Loop.Runner

  @note %{"done" => "wrote a", "fragile" => "a is thin on errors", "next" => "write b"}

  # Two tasks in `lib/` share a directory, which joins them under
  # batch_rule: :affinity (coding-loop/FR-347); these tests need the rotation.
  @overlap "[batch_rule: :overlap]"

  defp apart(ids),
    do: tasks(Enum.map(ids, fn {id, file} -> "#{id} Edit `lib/#{file}.ex`" end))

  @tag scenario: "coding-loop/FR-033/S1"
  test "the next session starts in the same worktree from the branch log and the last note",
       %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: apart([{"1.1", "a"}, {"1.2", "b"}])}}, config: @overlap)

    {{:ok, :converged, loop}, script} =
      run_loop(root, ["c"], [
        %{write: %{"lib/a.ex" => "a"}, note: @note},
        %{write: %{"lib/b.ex" => "b"}}
      ])

    [first, second] = ScriptedAgent.requests(script)
    assert second.resume == nil
    refute second.session == first.session
    assert second.cwd == first.cwd
    assert second.prompt =~ ~r/[0-9a-f]{7,} Edit `lib\/a\.ex`/
    assert second.prompt =~ "a is thin on errors"
    assert [_] = events(loop, "rotated")
  end

  @tag scenario: "coding-loop/FR-033/S2"
  test "a red tree's findings open the first prompt and the commit waits for a green tree",
       %{dir: dir} do
    body = apart([{"1.1", "a"}, {"1.2", "b"}]) |> String.replace("- [ ] 1.1", "- [x] 1.1")
    root = repo!(dir, %{"c" => %{tasks: body}}, files: %{"lib/old.ex" => "RED"})

    {{:ok, :converged, loop}, script} =
      run_loop(root, ["c"], [
        %{write: %{"lib/b.ex" => "b"}},
        %{write: %{"lib/old.ex" => "old"}}
      ])

    [first, _repair] = ScriptedAgent.requests(script)
    assert first.prompt =~ "lib/old.ex:1 RED marker"
    branch = "loop/c/#{String.slice(loop.id, 0, 8)}"
    assert subjects(root, branch) == ["Edit `lib/b.ex`"]
    assert git!(root, ["show", "#{branch}:lib/old.ex"]) == "old"
  end

  @tag scenario: "coding-loop/FR-033/S3"
  test "a parked task's diff stays off the next task and comes back with its answer",
       %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: apart([{"2.1", "a"}, {"2.2", "b"}])}})
    test = self()
    sees_a = fn req -> send(test, {:a?, File.exists?(Path.join(req.cwd, "lib/a.ex"))}) end

    {{:ok, :waiting, loop}, script} =
      run_loop(root, ["c"], [
        %{write: %{"lib/a.ex" => "wip", "openspec/changes/c/scr/001-why.md" => "evidence"}},
        %{run: sees_a, write: %{"lib/b.ex" => "b"}},
        %{run: sees_a, write: %{"lib/a.ex" => "a"}}
      ])

    [parked, _] = runs(loop)
    assert parked.ref =~ "refs/loop/"
    assert_received {:a?, false}

    assert {:ok, :converged} =
             Runner.answer(root, String.slice(parked.id, 0, 8), "go on",
               agent: ScriptedAgent,
               agent_opts: [script: script],
               check: fn d, _g, _b, _o -> check(d) end
             )

    assert_received {:a?, true}
    [first, next, answer] = ScriptedAgent.requests(script)
    refute next.session == first.session
    assert answer.resume == first.session
  end

  @tag scenario: "coding-loop/FR-033/S4"
  test "two sessions of the coder share one system prompt and settings", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: apart([{"1.1", "a"}, {"1.2", "b"}])}}, config: @overlap)

    {{:ok, :converged, _}, script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}, %{write: %{"lib/b.ex" => "b"}}])

    [first, second] = ScriptedAgent.requests(script)
    refute first.session == second.session
    assert first.system == second.system
    assert first.settings == second.settings
    assert first.schema == second.schema
    assert first.model == second.model
    refute first.prompt == second.prompt
  end

  @tag scenario: "coding-loop/FR-033/S5"
  test "inside a batch the task is committed and ticked before the next prompt", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One", "1.2 Two"])}})
    test = self()

    at_second = fn req ->
      send(test, {:tip, git!(req.cwd, ["log", "-1", "--format=%s"])})
      send(test, {:tasks, File.read!(Path.join(req.cwd, "openspec/changes/c/tasks.md"))})
    end

    {{:ok, :converged, _}, script} =
      run_loop(root, ["c"], [
        %{write: %{"lib/a.ex" => "a"}},
        %{run: at_second, write: %{"lib/b.ex" => "b"}}
      ])

    [first, second] = ScriptedAgent.requests(script)
    assert second.resume == first.session
    assert_received {:tip, "One"}
    assert_received {:tasks, tasks}
    assert tasks =~ "- [x] 1.1"
    assert tasks =~ "- [ ] 1.2"

    trees = for {:check, _, _, tree} <- collect(), do: tree
    assert trees == Enum.uniq(trees)
  end

  @tag scenario: "coding-loop/FR-033/S6"
  test "no model turn runs between sessions and the note crosses as written", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: apart([{"1.1", "a"}, {"1.2", "b"}])}}, config: @overlap)

    {{:ok, :converged, loop}, script} =
      run_loop(root, ["c"], [
        %{write: %{"lib/a.ex" => "a"}, note: @note},
        %{write: %{"lib/b.ex" => "b"}}
      ])

    assert length(ScriptedAgent.requests(script)) == 2
    [_, second] = ScriptedAgent.requests(script)
    assert second.prompt =~ JSON.encode!(@note)
    assert length(events(loop, "turn")) == 2
  end

  defp collect(acc \\ []) do
    receive do
      msg -> collect([msg | acc])
    after
      0 -> Enum.reverse(acc)
    end
  end
end
