# protects: coding-loop/FR-606 a commit the repository's hook refuses parks the run with the hook's reason and the checked tree kept, and a `subject:` answer commits that tree without a turn
defmodule Lagrange.Loop.CommitRefusedTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Runner

  @human "[plan_approval: :human, models: [coder: \"opus\", planner: \"opus\", fallback: \"sonnet\"]]"
  @proposed "[proposed_contract: \"proposed/contract.yaml\"]"

  # A commit-msg hook under `dir` for `root`: it refuses a message holding
  # `XFAIL`, or every message with `:all`.
  defp hook!(root, dir, refuses) do
    hooks = Path.join(dir, "hooks")
    File.mkdir_p!(hooks)
    hook = Path.join(hooks, "commit-msg")

    body =
      case refuses do
        :xfail ->
          """
          #!/bin/sh
          if grep -q 'XFAIL' "$1"; then
            echo "commit-msg: the message holds XFAIL on line 1" >&2
            exit 1
          fi
          """

        :lock_word ->
          """
          #!/bin/sh
          echo "commit-msg: the message names index.lock: say what holds it" >&2
          exit 1
          """

        :all ->
          """
          #!/bin/sh
          echo "commit-msg: this repository takes no commit" >&2
          exit 1
          """

        :noisy ->
          """
          #!/bin/sh
          cat >&2 <<'EOF'
          ==> gatehouse
          Compiling 3 files (.ex)
              warning: Gatehouse.TemplateLock.run/1 is undefined (module Gatehouse.TemplateLock is not available)
              │
           12 │     Gatehouse.TemplateLock.run(args)
              │                            ~
              │
              └─ lib/mix/tasks/gatehouse.template.ex:12:28: Mix.Tasks.Gatehouse.Template.run/1

          Generated gatehouse app
          ==> lagrange_loop
          Compiling 2 files (.ex)
          unrecorded-faults: lib/a.ex raises with no fault recorded
          ** (Mix) the commit is refused: unrecorded-faults
          EOF
          exit 1
          """
      end

    File.write!(hook, body)
    File.chmod!(hook, 0o755)
    git!(root, ["config", "core.hooksPath", hooks])
    root
  end

  defp note(subject),
    do: %{"done" => "did it", "fragile" => "nothing", "next" => "next", "subject" => subject}

  defp refused_verdict(loop) do
    assert [event] = Enum.filter(events(loop, "verdict"), & &1.data["commit_refused"])
    event.data
  end

  # The waiting run of S1: task 1.1 checked green, its commit refused.
  defp refused!(dir, steps \\ []) do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 Edit `lib/a.ex`"])}})
    hook!(root, dir, :xfail)

    {{:ok, :waiting, loop}, script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}, note: note("XFAIL subject")} | steps])

    [run] = runs(loop)
    {root, loop, script, run}
  end

  @tag scenario: "coding-loop/FR-606/S1"
  test "a refused task commit parks the run with the tree kept", %{dir: dir} do
    {root, loop, _script, run} = refused!(dir)

    assert run.state == :waiting
    assert run.ask =~ "the repository's hook refused the task commit of 1.1"
    assert run.ask =~ "commit-msg: the message holds XFAIL on line 1"
    assert run.ask =~ "subject: TEXT"
    assert run.ref == "refs/loop/#{String.slice(run.id, 0, 8)}/1.1"

    assert git!(root, ["show", "#{run.ref}:openspec/changes/c/tasks.md"]) =~ "- [x] 1.1"
    assert git!(root, ["show", "#{run.ref}:lib/a.ex"]) == "a"
    assert git!(worktree(loop), ["status", "--porcelain"]) == ""
    assert subjects(root, run.branch) == []

    data = refused_verdict(loop)
    assert data["verdict"] == "waiting"
    assert data["commit"] == "task"
    assert data["reason"] =~ "XFAIL on line 1"
    assert is_binary(data["tree"]) and is_binary(data["base"])

    assert [%{data: %{"exit" => exit}}] = events(loop, "loop_ended")
    assert exit == Runner.exit_code(:waiting)
  end

  @tag scenario: "coding-loop/FR-606/S1"
  test "the refusal ask names the refusing lines, not the hook's compile output", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 Edit `lib/a.ex`"])}})
    hook!(root, dir, :noisy)

    {{:ok, :waiting, loop}, _script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}, note: note("Edit the module")}])

    [run] = runs(loop)
    assert run.ask =~ "the repository's hook refused the task commit of 1.1"
    assert run.ask =~ "unrecorded-faults: lib/a.ex raises with no fault recorded"
    assert run.ask =~ "the commit is refused: unrecorded-faults"
    refute run.ask =~ "Compiling"
    refute run.ask =~ "==>"
    refute run.ask =~ "TemplateLock"
    assert refused_verdict(loop)["reason"] =~ "TemplateLock"
  end

  @tag scenario: "coding-loop/FR-606/S1"
  test "a hook that only prints index.lock is the hook", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 Edit `lib/a.ex`"])}})
    hook!(root, dir, :lock_word)
    test = self()

    {{:ok, :waiting, loop}, _script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}, note: note("Edit the module")}],
        waits: [sleep: &send(test, {:slept, &1})]
      )

    assert [%{ask: ask}] = runs(loop)
    assert ask =~ "subject: TEXT"
    assert ask =~ "the message names index.lock"
    refute_received {:slept, _}
  end

  @tag scenario: "coding-loop/FR-606/S1"
  test "a refused stable-part commit parks the parent task", %{dir: dir} do
    root =
      repo!(dir, %{"c" => %{tasks: tasks(["1.1 Build the lot"])}},
        config: "[session_tokens: 220_000, soft_share: 0.8]"
      )

    hook!(root, dir, :all)

    partial = %{
      "partial" => true,
      "done" => "half the lot",
      "not_done" => "the other half",
      "learned" => "lots are keyed by sku",
      "fragile" => "nothing",
      "next" => "write the rest",
      "stable_files" => ["lib/stock/lot.ex"],
      "rest_tokens" => 30_000
    }

    {{:ok, :waiting, loop}, _script} =
      run_loop(root, ["c"], [
        %{
          write: %{
            "lib/r1.ex" => "RED",
            "lib/r2.ex" => "RED",
            "lib/r3.ex" => "RED",
            "lib/stock/lot.ex" => "lot"
          },
          calls: [100_000, 180_000, 181_000],
          soft_note: partial
        }
      ])

    [run] = runs(loop)
    assert run.state == :waiting
    assert run.ask =~ "the repository's hook refused the stable-part commit of 1.1"
    assert run.ask =~ "this repository takes no commit"
    assert git!(root, ["show", "#{run.ref}:lib/stock/lot.ex"]) == "lot"
    assert git!(worktree(loop), ["status", "--porcelain"]) == ""
    assert subjects(root, run.branch) == []
    assert refused_verdict(loop)["commit"] == "stable-part"
  end

  # The answer's options: the scripted agent of the run and a check that
  # reports each run to the test.
  defp answering(script) do
    test = self()

    [
      agent: ScriptedAgent,
      agent_opts: [script: script],
      check: fn d, _, _, _ ->
        send(test, :checked)
        check(d)
      end
    ]
  end

  @tag scenario: "coding-loop/FR-606/S2"
  test "a subject answer commits the kept tree without a turn", %{dir: dir} do
    {root, loop, script, parked} = refused!(dir)
    kept = git!(root, ["rev-parse", "#{parked.ref}^{tree}"])

    assert {:ok, :converged} =
             Runner.answer(
               root,
               String.slice(parked.id, 0, 8),
               "subject: Add the stock check",
               answering(script)
             )

    assert subjects(root, parked.branch) == ["Add the stock check"]
    assert git!(root, ["rev-parse", "#{parked.branch}^{tree}"]) == kept
    assert [_first] = ScriptedAgent.requests(script)
    refute_received :checked

    assert [%{state: :converged}] = runs(loop)
    assert git!(worktree(loop), ["status", "--porcelain"]) == ""

    assert [%{data: %{"task" => "1.1", "answered" => true, "subject" => "Add the stock check"}}] =
             events(loop, "closed")
  end

  @tag scenario: "coding-loop/FR-606/S3"
  test "another answer resumes the coder with the hook's reason", %{dir: dir} do
    {root, loop, script, parked} =
      refused!(dir, [%{write: %{"lib/a.ex" => "a2"}, note: note("Edit the module")}])

    assert {:ok, :converged} =
             Runner.answer(
               root,
               String.slice(parked.id, 0, 8),
               "use an English subject",
               answering(script)
             )

    [_first, turn] = ScriptedAgent.requests(script)
    assert turn.prompt =~ "use an English subject"
    assert turn.prompt =~ "commit-msg: the message holds XFAIL on line 1"
    assert_received :checked

    assert subjects(root, parked.branch) == ["Edit the module"]
    assert git!(root, ["show", "#{parked.branch}:lib/a.ex"]) == "a2"
    assert [%{state: :converged}] = runs(loop)
  end

  @tag scenario: "coding-loop/FR-606/S4"
  test "a refused plan commit parks the plan run", %{dir: dir} do
    root = repo!(dir, %{"c" => unplanned()}, config: @human, openspec: @proposed)
    hook!(root, dir, :all)

    {{:ok, :waiting, loop}, _script} = run_plan(root, "c", [%{write: plan_files("c")}])

    [run] = runs(loop)
    assert run.state == :waiting
    assert run.ask =~ "the repository's hook refused the plan commit"
    assert run.ask =~ "this repository takes no commit"
    assert refused_verdict(loop)["commit"] == "plan"
  end
end
