defmodule Lagrange.Loop.BriefTurnTest do
  # protects: coding-loop/FR-2164 a thin deep task is briefed by one planner-entry turn before its coder starts, the edit checked and kept uncommitted
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Store.Event

  @tasks_md "openspec/changes/c/tasks.md"
  @thin "2.1 Hold the account per model {tier: deep} {tokens: 1000}"
  @other "2.2 Edit `lib/other.ex` for `fixture-x/FR-201/S1` {tier: standard} {tokens: 1000}"
  @file_named "packages/lagrange_loop/lib/lagrange/loop/limit_hold.ex"
  @scenario "coding-loop/FR-2168/S1"

  defp change(lines, radius \\ "coupled"),
    do: planned("status: approved\n", %{tasks: tasks(lines), radius: radius})

  defp launched(script),
    do: for(r <- ScriptedAgent.requests(script), do: {r.model[:model], r.model[:effort]})

  defp tasks_md(root), do: File.read!(Path.join(root, @tasks_md))

  defp branch(loop), do: "loop/c/#{String.slice(loop.id, 0, 8)}"

  defp briefed(body, from, to), do: String.replace(body, from, to, global: false)

  # The brief step: writes `body` as the change's tasks.md and reports the head it saw.
  defp brief_step(body, test),
    do: %{
      write: %{@tasks_md => body},
      run: fn r -> send(test, {:brief_head, git!(r.cwd, ["rev-parse", "HEAD"])}) end
    }

  defp coder_step(test),
    do: %{
      write: %{"lib/hold.ex" => "ok"},
      run: fn r ->
        send(
          test,
          {:coder_saw,
           %{
             head: git!(r.cwd, ["rev-parse", "HEAD"]),
             status: git!(r.cwd, ["status", "--porcelain"]),
             tasks: File.read!(Path.join(r.cwd, @tasks_md))
           }}
        )
      end
    }

  @tag scenario: "coding-loop/FR-2164/S1"
  test "a thin deep task is briefed on the planner entry, re-tiered standard, and its coder launches on standard with no commit between",
       %{dir: dir} do
    root = repo!(dir, %{"c" => change([@thin])})
    test = self()

    body =
      briefed(
        tasks_md(root),
        "{tier: deep}",
        "in `#{@file_named}`, proven by `#{@scenario}` {tier: standard}"
      )

    {{:ok, :converged, loop}, script} =
      run_loop(root, ["c"], [brief_step(body, test), coder_step(test)])

    assert launched(script) == [{"opus", "high"}, {"sonnet", "medium"}]
    [brief, coder] = ScriptedAgent.requests(script)
    assert brief.prompt =~ "Brief task 2.1"
    refute coder.prompt =~ "Brief task 2.1"

    assert_received {:brief_head, brief_head}
    assert_received {:coder_saw, saw}
    assert saw.head == brief_head
    assert saw.status =~ "tasks.md"
    assert saw.tasks =~ "{tier: standard}"

    landed = git!(root, ["show", "#{branch(loop)}:#{@tasks_md}"])
    assert landed =~ "- [x] 2.1 Hold the account per model"
    assert landed =~ @file_named
    assert landed =~ @scenario
    assert landed =~ "{tier: standard}"

    assert [%{data: %{"role" => "brief", "tier" => "brief"}}, %{data: %{"role" => "coder"}}] =
             events(loop, "turn")

    assert [%{data: %{"outcome" => "kept", "tier" => "standard"}}] = events(loop, "brief")
  end

  @tag scenario: "coding-loop/FR-2164/S2"
  test "a thin deep task of a critical change is not briefed", %{dir: dir} do
    root = repo!(dir, %{"c" => change([@thin], "critical")})

    {{:ok, :converged, loop}, script} =
      run_loop(root, ["c"], [%{write: %{"lib/hold.ex" => "ok"}}])

    assert launched(script) == [{"opus", "high"}]
    assert events(loop, "brief") == []
    refute Enum.any?(events(loop, "turn"), &(&1.data["role"] == "brief"))
  end

  test "a guarded path, a briefed marker, a task that is not thin and brief: false take no brief",
       %{dir: dir} do
    cases = [
      {"guards", [@thin, "2.2 Keep `lib/guarded.ex` {tier: standard} {tokens: 1000}"], "[]",
       %{"openspec/guards.txt" => "lib/guarded.ex\n"}},
      {"marker", ["2.1 Hold the account per model {tier: deep} {briefed: hard} {tokens: 1000}"],
       "[]", %{}},
      {"full",
       ["2.1 Hold in `lib/hold.ex` for `fixture-x/FR-201/S1` {tier: deep} {tokens: 1000}"], "[]",
       %{}},
      {"off", [@thin], "[brief: false]", %{}}
    ]

    for {name, lines, config, files} <- cases do
      root = repo!(Path.join(dir, name), %{"c" => change(lines)}, config: config, files: files)
      steps = for _ <- lines, do: %{write: %{"lib/hold.ex" => "ok #{System.unique_integer()}"}}
      {{:ok, :converged, loop}, script} = run_loop(root, ["c"], steps)

      assert {name, hd(launched(script))} == {name, {"opus", "high"}}
      assert {name, events(loop, "brief")} == {name, []}
    end
  end

  @tag scenario: "coding-loop/FR-2164/S3"
  test "a task briefed twice without success is not briefed again and runs deep unchanged",
       %{dir: dir} do
    root = repo!(dir, %{"c" => change([@thin])})
    before = tasks_md(root)

    for outcome <- ["refused", "failed"] do
      Ash.create!(
        Event,
        %{
          repo_root: root,
          change: "c",
          task: "2.1",
          kind: "brief",
          data: %{"task" => "2.1", "outcome" => outcome}
        },
        action: :record
      )
    end

    {{:ok, :converged, loop}, script} =
      run_loop(root, ["c"], [%{write: %{"lib/hold.ex" => "ok"}}])

    assert launched(script) == [{"opus", "high"}]
    assert events(loop, "brief") == []
    refute Enum.any?(events(loop, "turn"), &(&1.data["role"] == "brief"))

    landed = git!(root, ["show", "#{branch(loop)}:#{@tasks_md}"])

    assert String.trim_trailing(landed) ==
             before |> String.replace("- [ ] 2.1", "- [x] 2.1") |> String.trim_trailing()
  end

  test "a failed brief turn leaves the task unchanged and its coder runs deep", %{dir: dir} do
    root = repo!(dir, %{"c" => change([@thin])})
    test = self()

    {{:ok, :converged, loop}, script} =
      run_loop(root, ["c"], [%{exit: 1}, coder_step(test)])

    assert launched(script) == [{"opus", "high"}, {"opus", "high"}]
    assert_received {:coder_saw, saw}
    assert saw.status == ""
    assert [%{data: %{"outcome" => "failed"}}] = events(loop, "brief")
  end

  @tag scenario: "coding-loop/FR-2164/S4"
  test "a brief that also rewrites task 2.2 is discarded and recorded as brief_rejected",
       %{dir: dir} do
    root = repo!(dir, %{"c" => change([@thin, @other])})
    test = self()
    before = tasks_md(root)

    body =
      before
      |> briefed("{tier: deep}", "in `#{@file_named}`, proven by `#{@scenario}` {tier: standard}")
      |> briefed("Edit `lib/other.ex`", "Rewrite `lib/other.ex`")

    {{:ok, :converged, loop}, script} =
      run_loop(root, ["c"], [
        brief_step(body, test),
        coder_step(test),
        %{write: %{"lib/other.ex" => "ok"}}
      ])

    assert [{"opus", "high"}, {"opus", "high"} | _] = launched(script)
    assert_received {:coder_saw, saw}
    assert saw.tasks == before
    assert saw.status == ""

    assert [%{data: %{"task" => "2.1", "reason" => reason}}] = events(loop, "brief_rejected")
    assert reason =~ "2.2"
  end

  test "a brief that drops a word or lowers to mechanical is discarded", %{dir: dir} do
    edits = [
      {"words",
       &briefed(
         &1,
         "Hold the account per model {tier: deep}",
         "Hold `lib/x.ex` for `#{@scenario}` {tier: standard}"
       ), "word"},
      {"mechanical",
       &briefed(&1, "{tier: deep}", "in `lib/x.ex` for `#{@scenario}` {tier: mechanical}"),
       "tier"},
      {"file", nil, "lib/stray.ex"}
    ]

    for {name, edit, expected} <- edits do
      root = repo!(Path.join(dir, name), %{"c" => change([@thin])})
      before = tasks_md(root)

      brief =
        if edit,
          do: %{write: %{@tasks_md => edit.(before)}},
          else: %{write: %{"lib/stray.ex" => "x"}}

      {{:ok, :converged, loop}, script} =
        run_loop(root, ["c"], [brief, %{write: %{"lib/hold.ex" => "ok"}}])

      assert {name, launched(script)} == {name, [{"opus", "high"}, {"opus", "high"}]}
      assert [%{data: %{"reason" => reason}}] = events(loop, "brief_rejected")
      assert {name, reason =~ expected} == {name, true}
      landed = git!(root, ["show", "#{branch(loop)}:#{@tasks_md}"])

      assert String.trim_trailing(landed) ==
               before |> String.replace("- [ ] 2.1", "- [x] 2.1") |> String.trim_trailing()
    end
  end
end
