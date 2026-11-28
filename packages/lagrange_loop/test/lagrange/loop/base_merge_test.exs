# protects: the runner brings a moved base into the loop branch before a turn, and parks on a conflict
defmodule Lagrange.Loop.BaseMergeTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Git, Runner}

  @scr "openspec/changes/c/scr/001-needs-the-base.md"

  defp root!(dir),
    do:
      repo!(dir, %{
        "c" => %{tasks: "## 2. Work\n\n- [ ] 2.1 Edit `lib/a.ex`\n- [ ] 2.2 Edit `lib/b.ex`\n"}
      })

  defp land!(root, path, body) do
    write!(root, path, body)
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "land #{path}"])
    git!(root, ["rev-parse", "HEAD"])
  end

  defp branch(loop), do: "loop/c/#{String.slice(loop.id, 0, 8)}"

  defp parked_run(loop), do: Enum.find(runs(loop), &(&1.state == :waiting))

  defp answer(root, run, script, text \\ "main has it now") do
    Runner.answer(root, String.slice(run.id, 0, 8), text,
      agent: ScriptedAgent,
      agent_opts: [script: script],
      check: fn d, _g, _b, _o -> check(d) end
    )
  end

  @tag scenario: "coding-loop/FR-253/S1"
  test "a base that moved during a task is merged before the next task's turn", %{dir: dir} do
    root = root!(dir)
    test = self()

    steps = [
      %{
        write: %{"lib/a.ex" => "a"},
        run: fn _ -> send(test, {:landed, land!(root, "lib/landed.ex", "landed")}) end
      },
      %{
        write: %{"lib/b.ex" => "b"},
        run: fn r -> send(test, {:seen, File.exists?(Path.join(r.cwd, "lib/landed.ex"))}) end
      }
    ]

    {{:ok, :converged, loop}, script} = run_loop(root, ["c"], steps)

    assert_received {:landed, landed}
    assert_received {:seen, true}
    assert [merged] = events(loop, "base_merged")
    assert merged.change == "c"
    assert merged.data["base"] == "main"
    assert merged.data["commit"] == landed
    assert merged.data["to"] != merged.data["from"]
    assert {:ok, _} = Git.run(root, ["merge-base", "--is-ancestor", landed, branch(loop)])

    for r <- ScriptedAgent.requests(script),
        do: assert(r.prompt =~ "merges the base into the branch before each turn")
  end

  @tag scenario: "coding-loop/FR-253/S2"
  test "a base that moved while a task waited is merged before the answer's turn, the kept diff on top",
       %{dir: dir} do
    root = root!(dir)
    test = self()

    steps = [
      %{write: %{"lib/a.ex" => "wip", @scr => "evidence: needs the base"}},
      %{write: %{"lib/b.ex" => "b"}},
      %{
        write: %{"lib/a.ex" => "a"},
        run: fn r ->
          send(
            test,
            {:answer_tree, File.exists?(Path.join(r.cwd, "lib/landed.ex")),
             File.read!(Path.join(r.cwd, "lib/a.ex"))}
          )
        end
      }
    ]

    {{:ok, :waiting, loop}, script} = run_loop(root, ["c"], steps)
    assert events(loop, "base_merged") == []
    landed = land!(root, "lib/landed.ex", "landed")

    assert {:ok, :converged} = answer(root, parked_run(loop), script)

    assert_received {:answer_tree, true, "wip"}
    assert [%{change: "c", data: %{"commit" => ^landed}}] = events(loop, "base_merged")
  end

  @tag scenario: "coding-loop/FR-253/S3"
  test "a base that conflicts parks the task with its paths and leaves the tree as it was",
       %{dir: dir} do
    root = root!(dir)

    steps = [
      %{
        write: %{"lib/app.ex" => "loop side\n"},
        run: fn _ -> land!(root, "lib/app.ex", "main side\n") end
      },
      %{write: %{"lib/b.ex" => "b"}}
    ]

    {{:ok, :waiting, loop}, script} = run_loop(root, ["c"], steps)
    wt = worktree(loop)

    assert length(ScriptedAgent.requests(script)) == 1
    parked = parked_run(loop)
    assert parked.task == "2.2"
    assert parked.ask =~ "lib/app.ex"
    assert parked.ask =~ "main"
    assert events(loop, "base_merged") == []
    assert [%{data: %{"paths" => ["lib/app.ex"]}}] = events(loop, "base_conflict")
    assert git!(wt, ["rev-parse", "HEAD"]) == git!(root, ["rev-parse", branch(loop)])
    assert subjects(root, branch(loop)) == ["C 2.1"]
    assert Git.changed(wt) == []
    assert Git.commit(wt, "MERGE_HEAD") == nil
  end

  @tag scenario: "coding-loop/FR-253/S4"
  test "a base that did not move is not merged and records nothing", %{dir: dir} do
    root = root!(dir)

    {{:ok, :converged, loop}, _} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}, %{write: %{"lib/b.ex" => "b"}}])

    assert events(loop, "base_merged") == []
    assert events(loop, "base_conflict") == []
    assert git!(root, ["log", "--merges", "--format=%H", "main..#{branch(loop)}"]) == ""
  end

  test "under base_moved: :merge a conflict a rule resolves is answered by the rule, with no merge turn",
       %{dir: dir} do
    tasks =
      "## 2. Work\n\n- [ ] 2.1 Edit `lib/a.ex`\n- [ ] 2.2 Edit `lib/b.ex`\n- [ ] 2.3 Edit `lib/d.ex`\n"

    root =
      repo!(dir, %{"c" => %{tasks: tasks}},
        config: "[standing: [base_moved: :merge]]",
        files: %{"mix.lock" => "v1\n"}
      )

    File.mkdir_p!(Path.join(dir, "verdicts"))
    fixture = git!(root, ["rev-parse", "HEAD"])

    steps = [
      %{write: %{"lib/a.ex" => "a"}, run: fn _ -> land!(root, "mix.lock", "v2\n") end},
      # Main is rewritten to another pin, so the next merge conflicts in the lock alone.
      %{
        write: %{"lib/b.ex" => "b"},
        run: fn _ ->
          git!(root, ["reset", "-q", "--hard", fixture])
          land!(root, "mix.lock", "v3\n")
        end
      },
      %{write: %{"lib/d.ex" => "d"}}
    ]

    {{:ok, :converged, loop}, script} =
      run_loop(root, ["c"], steps, refetch: fn _tmp -> :ok end)

    assert [%{data: %{"rule" => "lock", "paths" => ["mix.lock"]}}] = events(loop, "rule_answered")
    assert events(loop, "standing_merge") == []
    assert length(ScriptedAgent.requests(script)) == 3
  end
end
