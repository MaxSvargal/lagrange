# protects: coding-loop/FR-790 an answer keeps the run's uncommitted files under a ref, puts them back on top of the kept diff, hands a conflict to the turn, and keeps the refusal when the setting is off
defmodule Lagrange.Loop.AnswerUncommittedTest do
  use Lagrange.Loop.Case, async: true

  import ExUnit.CaptureIO, only: [with_io: 1]

  alias Lagrange.Loop.Runner

  @scr "openspec/changes/c/scr/001-why.md"
  @tasks "openspec/changes/c/tasks.md"

  # A parked run whose kept ref adds `lib/b.ex` ("wip"); its worktree stays.
  defp parked!(dir, opts \\ []) do
    test = self()

    root =
      repo!(dir, %{"c" => %{tasks: tasks(["2.1 Edit `lib/a.ex`", "2.2 Edit `lib/b.ex`"])}}, opts)

    seen = fn req ->
      send(
        test,
        {:turn, req.prompt, File.read(Path.join(req.cwd, "lib/b.ex")),
         File.read!(Path.join(req.cwd, @tasks)),
         git!(req.cwd, ["diff", "--cached", "--name-only"])}
      )
    end

    {{:ok, :waiting, loop}, script} =
      run_loop(root, ["c"], [
        %{write: %{"lib/a.ex" => "a"}},
        %{write: %{"lib/b.ex" => "wip", @scr => "evidence"}},
        %{run: seen, write: %{"lib/b.ex" => "b"}}
      ])

    run = Enum.find(runs(loop), &(&1.state == :waiting))
    {root, loop, script, run, worktree(loop)}
  end

  defp answer(root, run, script) do
    with_io(fn ->
      Runner.answer(root, String.slice(run.id, 0, 8), "go on",
        agent: ScriptedAgent,
        agent_opts: [script: script],
        check: fn d, _, _, _ -> check(d) end,
        prepare: false
      )
    end)
  end

  defp aside_ref(run), do: "refs/loop/#{String.slice(run.id, 0, 8)}/#{run.task}-uncommitted"

  defp edit_tasks!(wt),
    do:
      File.write!(Path.join(wt, @tasks), File.read!(Path.join(wt, @tasks)) <> "\nnote: by hand\n")

  @tag scenario: "coding-loop/FR-790/S1"
  test "an uncommitted tasks.md edit survives the answer", %{dir: dir} do
    {root, loop, script, run, wt} = parked!(dir)
    edit_tasks!(wt)

    {result, out} = answer(root, run, script)

    assert {:ok, _} = result
    assert_received {:turn, _prompt, {:ok, "wip"}, tasks, ""}
    assert tasks =~ "note: by hand"
    assert out =~ @tasks
    assert out =~ aside_ref(run)
    assert git!(root, ["cat-file", "-t", aside_ref(run)]) == "commit"

    assert Enum.any?(
             events(loop, "worktree_restored"),
             &(&1.data["ref"] == aside_ref(run) and @tasks in &1.data["files"])
           )
  end

  @tag scenario: "coding-loop/FR-790/S2"
  test "a conflicting file goes to the turn", %{dir: dir} do
    {root, _loop, script, run, wt} = parked!(dir)
    File.mkdir_p!(Path.join(wt, "lib"))
    File.write!(Path.join(wt, "lib/b.ex"), "mine\n")

    {result, _out} = answer(root, run, script)

    assert {:ok, _} = result
    assert_received {:turn, prompt, {:ok, body}, _tasks, _staged}
    assert prompt =~ "lib/b.ex"
    assert prompt =~ aside_ref(run)
    assert body =~ ~r/^<{7}/m
    assert git!(root, ["show", aside_ref(run) <> ":lib/b.ex"]) == "mine"
  end

  @tag scenario: "coding-loop/FR-790/S3"
  test "a restore that already happened is not repeated", %{dir: dir} do
    {root, _loop, script, run, wt} = parked!(dir)
    git!(wt, ["cherry-pick", "--no-commit", run.ref])
    git!(wt, ["reset", "-q"])

    {result, out} = answer(root, run, script)

    assert {:ok, _} = result
    assert out =~ "the kept diff was already on the worktree"
    assert_received {:turn, _prompt, {:ok, "wip"}, _tasks, ""}
  end

  @tag scenario: "coding-loop/FR-790/S4"
  test "the switch keeps today's refusal", %{dir: dir} do
    {root, loop, script, run, wt} = parked!(dir, config: "[answer_keeps_uncommitted: false]")
    edit_tasks!(wt)
    File.mkdir_p!(Path.join(wt, "lib"))
    File.write!(Path.join(wt, "lib/b.ex"), "mine\n")

    {result, _out} = answer(root, run, script)

    assert {:error, reason} = result
    assert reason =~ "uncommitted changes in"
    assert reason =~ "lib/b.ex"
    assert Enum.find(runs(loop), &(&1.id == run.id)).state == :waiting
    refute_received {:turn, _, _, _, _}
  end
end
