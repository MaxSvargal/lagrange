# protects: coding-loop/FR-1941, coding-loop/FR-1942 and coding-loop/FR-1943, the runner settles a base move, an empty task commit and a harness red itself, writing a rule answer row instead of an ask row
defmodule Lagrange.Loop.SettleMechanicalStopsTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{BaseRule, Causes, Gate, Inbox}

  @tasks "openspec/changes/c/tasks.md"
  @measurements "docs/agents/measurements.md"

  setup %{dir: dir} do
    stream = Path.join([dir, "verdicts", "stream.jsonl"])
    File.mkdir_p!(Path.dirname(stream))
    {:ok, stream: stream}
  end

  defp rows(stream) do
    case File.read(stream) do
      {:ok, body} -> body |> String.split("\n", trim: true) |> Enum.map(&JSON.decode!/1)
      {:error, _} -> []
    end
  end

  defp row(stream, kind), do: Enum.filter(rows(stream), &(&1["row"] == kind))

  defp commit!(root, files) do
    for {path, body} <- files, do: write!(root, path, body)
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "edit"])
  end

  defp note, do: %{"done" => "did it", "fragile" => "nothing", "next" => "next"}

  @tag scenario: "coding-loop/FR-1941/S1"
  test "a lock both sides changed is the base's with the refetch's entries, and tasks.md and measurements.md keep both sides",
       %{dir: dir} do
    root =
      repo!(dir, %{"c" => %{tasks: tasks(["1.1 One", "1.2 Two"])}},
        files: %{"mix.lock" => "base\n", @measurements => "m0\n"}
      )

    tasks = File.read!(Path.join(root, @tasks))
    git!(root, ["checkout", "-q", "-b", "b"])

    commit!(root, %{
      "mix.lock" => "branch\n",
      @tasks => tasks <> "- [ ] 1.3 Branch\n",
      @measurements => "m0\nbranch\n"
    })

    git!(root, ["checkout", "-q", "main"])

    commit!(root, %{
      "mix.lock" => "main\n",
      @tasks => tasks <> "- [ ] 1.3 Main\n",
      @measurements => "m0\nmain\n"
    })

    git!(root, ["checkout", "-q", "b"])
    paths = ["mix.lock", @measurements, @tasks]

    refetch = fn tmp ->
      File.write!(Path.join(tmp, "mix.lock"), File.read!(Path.join(tmp, "mix.lock")) <> "dep\n")
      :ok
    end

    assert {:answered, %{rules: rules, merge: merge}} =
             BaseRule.attempt(root, "main", paths, refetch: refetch)

    assert rules == %{"mix.lock" => "lock", @measurements => "both", @tasks => "both"}
    assert git!(root, ["rev-parse", "HEAD"]) == merge
    assert git!(root, ["show", "HEAD:mix.lock"]) == "main\ndep"
    assert git!(root, ["show", "HEAD:" <> @tasks]) =~ "- [ ] 1.3 Branch\n- [ ] 1.3 Main"
    assert git!(root, ["show", "HEAD:" <> @measurements]) == "m0\nbranch\nmain"
    assert git!(root, ["status", "--porcelain"]) == ""
  end

  @tag scenario: "coding-loop/FR-1941/S2"
  test "a conflict in any other file leaves the branch as it was", %{dir: dir} do
    root =
      repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}}, files: %{"lib/a.ex" => "a0\n"})

    git!(root, ["checkout", "-q", "-b", "b"])
    commit!(root, %{"lib/a.ex" => "branch\n", "mix.lock" => "branch\n"})
    head = git!(root, ["rev-parse", "HEAD"])
    git!(root, ["checkout", "-q", "main"])
    commit!(root, %{"lib/a.ex" => "main\n", "mix.lock" => "main\n"})
    git!(root, ["checkout", "-q", "b"])

    assert {:left, "no rule covers lib/a.ex"} =
             BaseRule.attempt(root, "main", ["lib/a.ex", "mix.lock"], [])

    assert git!(root, ["rev-parse", "HEAD"]) == head
  end

  @tag scenario: "coding-loop/FR-1941/S3"
  test "a base move a rule merges writes a rule answer row and no ask row",
       %{dir: dir, stream: stream} do
    root =
      repo!(
        dir,
        %{
          "c" => %{tasks: "## 2. Work\n\n- [ ] 2.1 Edit `lib/a.ex`\n- [ ] 2.2 Edit `lib/b.ex`\n"}
        },
        files: %{@measurements => "m0\n"}
      )

    test = self()

    steps = [
      %{
        write: %{"lib/a.ex" => "a", @measurements => "m0\nloop\n"},
        run: fn _ -> commit!(root, %{@measurements => "m0\nmain\n"}) end
      },
      %{
        write: %{"lib/b.ex" => "b"},
        run: fn r -> send(test, {:measured, File.read!(Path.join(r.cwd, @measurements))}) end
      }
    ]

    {{:ok, :converged, loop}, _script} = run_loop(root, ["c"], steps)

    assert_received {:measured, "m0\nloop\nmain\n"}
    assert [%{data: %{"rule" => "both"}}] = events(loop, "rule_answered")
    assert [%{"rule" => "both", "paths" => [@measurements]}] = row(stream, "rule_answer")
    assert row(stream, "ask") == []
    assert Inbox.waiting(root) == []
    assert Enum.all?(runs(loop), &(&1.state == :converged))
  end

  @tag scenario: "coding-loop/FR-1942/S1"
  test "an empty task commit on a HEAD that already ticks the task closes it there",
       %{dir: dir, stream: stream} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 Edit `lib/a.ex`"])}})

    # The coder commits the work and the tick itself, so the runner finds nothing to stage.
    step = %{
      note: note(),
      run: fn r ->
        body = File.read!(Path.join(r.cwd, @tasks))
        commit!(r.cwd, %{"lib/a.ex" => "a", @tasks => String.replace(body, "- [ ]", "- [x]")})
      end
    }

    {{:ok, :converged, loop}, _script} = run_loop(root, ["c"], [step])

    [run] = runs(loop)
    assert run.state == :converged
    head = git!(root, ["rev-parse", run.branch])
    assert [%{data: %{"rule" => "committed", "commit" => ^head}}] = events(loop, "rule_answered")
    assert [%{data: %{"commit" => ^head}}] = events(loop, "closed")
    assert [%{"rule" => "committed", "run" => id}] = row(stream, "rule_answer")
    assert id == run.id
    assert row(stream, "ask") == []
  end

  defp harness(line), do: Gate.parse(line <> "\n", 1)

  @tag scenario: "coding-loop/FR-1943/S1"
  test "a harness red is checked again up to two times with no ask", %{dir: dir, stream: stream} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 Edit `lib/a.ex`"])}})
    {:ok, reds} = Agent.start_link(fn -> 2 end)

    check = fn d, _gate, _base, _opts ->
      if File.exists?(Path.join(d, "lib/a.ex")) and
           Agent.get_and_update(reds, &{&1 > 0, &1 - 1}),
         do: harness("** (Mix) Could not start application gatehouse"),
         else: check(d)
    end

    {{:ok, :converged, loop}, script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}], check: check)

    assert length(ScriptedAgent.requests(script)) == 1
    assert [%{data: %{"try" => 1}}, %{data: %{"try" => 2}}] = events(loop, "harness_retry")
    assert [_, _] = Enum.filter(row(stream, "rule_answer"), &(&1["rule"] == "harness_retry"))
    assert row(stream, "ask") == []
    assert [%{state: :converged}] = runs(loop)
  end

  @tag scenario: "coding-loop/FR-1943/S2"
  test "a third harness red is one ask per cause across changes", %{dir: dir} do
    root =
      repo!(dir, %{
        "c" => %{tasks: tasks(["1.1 Edit `lib/a.ex`"])},
        "d" => %{tasks: tasks(["1.1 Edit `lib/b.ex`"])}
      })

    check = fn d, _gate, _base, _opts ->
      if Enum.any?(~w(lib/a.ex lib/b.ex), &File.exists?(Path.join(d, &1))),
        do: harness("** (Mix) the dependencies do not match mix.lock: #{d}"),
        else: check(d)
    end

    for {change, file} <- [{"c", "lib/a.ex"}, {"d", "lib/b.ex"}] do
      {{:ok, :waiting, loop}, _} =
        run_loop(root, [change], [%{write: %{file => change}}], check: check)

      [run] = runs(loop)
      assert run.kind == "harness"
      assert run.ask =~ "a harness fault (harness)"
      assert run.ask =~ "; retried 2 times; cause: deps_lock;"
      assert run.ask =~ "answer --cause ID"
      assert [_, _] = events(loop, "harness_retry")
    end

    causes = Enum.filter(Causes.all(root, ["c", "d"]), &(&1.kind == :cause))
    assert [%{shape: "harness cause deps_lock", open: [_, _]}] = causes
    assert [%{data: %{"raised" => 2}}] = Enum.filter(Inbox.items(root), &(&1.kind == "raised"))
  end

  @tag scenario: "coding-loop/FR-1943/S2"
  test "a machine park ends the run before another task starts a session", %{dir: dir} do
    root =
      repo!(dir, %{
        "c" => %{tasks: tasks(["1.1 Edit `lib/a.ex`"])},
        "d" => %{tasks: tasks(["1.1 Edit `lib/b.ex`"])}
      })

    check = fn d, _gate, _base, _opts ->
      if Enum.any?(~w(lib/a.ex lib/b.ex), &File.exists?(Path.join(d, &1))),
        do:
          Map.merge(check(d), %{
            passed: false,
            environment: :not_ready,
            fix: "run mix deps.get in the worktree"
          }),
        else: check(d)
    end

    {{:ok, :waiting, loop}, script} =
      run_loop(
        root,
        ["c", "d"],
        [%{write: %{"lib/a.ex" => "a"}}, %{write: %{"lib/b.ex" => "b"}}],
        check: check
      )

    assert [_one] = ScriptedAgent.requests(script)
    assert [%{change: "c", state: :waiting}] = runs(loop)
    assert [%{change: "d"}] = events(loop, "held")
  end
end
