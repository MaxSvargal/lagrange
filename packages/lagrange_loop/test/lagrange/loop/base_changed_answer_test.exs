# protects: coding-loop/FR-798 a resumed run records what base it got and its turn says so
defmodule Lagrange.Loop.BaseChangedAnswerTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Runner

  @scr "openspec/changes/c/scr/001-needs-the-base.md"

  defp land!(root, path, body) do
    write!(root, path, body)
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "land #{path}"])
    git!(root, ["rev-parse", "HEAD"])
  end

  defp parked_run(loop), do: Enum.find(runs(loop), &(&1.state == :waiting))

  defp answer(root, run, script, text) do
    Runner.answer(root, String.slice(run.id, 0, 8), text,
      agent: ScriptedAgent,
      agent_opts: [script: script],
      check: fn d, _g, _b, _o -> check(d) end
    )
  end

  defp parked!(dir) do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 Edit `lib/app.ex`"])}})
    test = self()

    steps = [
      %{write: %{"lib/app.ex" => "wip\n", @scr => "evidence: needs an approved contract"}},
      %{write: %{"lib/app.ex" => "done\n"}, run: fn r -> send(test, {:prompt, r.prompt}) end}
    ]

    {{:ok, :waiting, loop}, script} = run_loop(root, ["c"], steps)
    {root, loop, script, parked_run(loop)}
  end

  describe "coding-loop/FR-798" do
    @tag scenario: "coding-loop/FR-798/S1"
    test "an answer over an unchanged base says so", %{dir: dir} do
      {root, loop, script, run} = parked!(dir)
      base = git!(root, ["rev-parse", "main"])

      assert {:ok, _} = answer(root, run, script, "merge main")

      assert [%{data: %{"commit" => ^base, "base" => "main"}}] = events(loop, "base_current")
      assert events(loop, "base_skipped") == []
      assert events(loop, "base_merged") == []
      assert_received {:prompt, prompt}
      assert prompt =~ "Base: main at #{String.slice(base, 0, 8)} is already in the branch."
    end

    @tag scenario: "coding-loop/FR-798/S2"
    test "a dirty worktree is named", %{dir: dir} do
      {root, loop, script, run} = parked!(dir)
      write!(worktree(loop), "notes.txt", "a person's note\n")
      land!(root, "lib/other.ex", "defmodule Other do\nend\n")

      assert {:ok, _} = answer(root, run, script, "merge main")

      assert [%{data: %{"reason" => reason}}] = events(loop, "base_skipped")
      assert reason =~ "uncommitted changes in notes.txt"
      assert events(loop, "base_current") == []
      assert events(loop, "base_merged") == []
      assert_received {:prompt, prompt}
      assert prompt =~ "Base: main was not brought: uncommitted changes in notes.txt"
    end

    test "an answer over a moved base merges it and names both commits", %{dir: dir} do
      {root, loop, script, run} = parked!(dir)
      landed = land!(root, "lib/other.ex", "defmodule Other do\nend\n")

      assert {:ok, _} = answer(root, run, script, "merge main")

      assert [%{data: %{"commit" => ^landed}}] = events(loop, "base_merged")
      assert events(loop, "base_current") == []
      assert events(loop, "base_skipped") == []
      assert_received {:prompt, prompt}
      assert prompt =~ "Base: main at #{String.slice(landed, 0, 8)} was merged into the branch"
    end

    test "a waiting verdict keeps the base commit the run parked on", %{dir: dir} do
      {root, loop, _script, run} = parked!(dir)
      base = git!(root, ["rev-parse", "main"])

      assert [_ | _] = verdicts = events(loop, "verdict")

      assert %{data: %{"base_at_park" => ^base}} =
               verdicts
               |> Enum.filter(&(&1.task_run_id == run.id and &1.data["verdict"] == "waiting"))
               |> List.last()
    end
  end
end
