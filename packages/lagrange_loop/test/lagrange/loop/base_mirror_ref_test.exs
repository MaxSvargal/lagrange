# protects: coding-loop/FR-805 the base is merged by the mirror ref the loop tracks
defmodule Lagrange.Loop.BaseMirrorRefTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Git, Runner}

  @scr "openspec/changes/c/scr/001-needs-the-base.md"

  defp parked!(dir) do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 Edit `lib/app.ex`"])}})
    test = self()

    steps = [
      %{write: %{"lib/app.ex" => "wip\n", @scr => "evidence: needs the base"}},
      %{write: %{"lib/app.ex" => "done\n"}, run: fn r -> send(test, {:prompt, r.prompt}) end}
    ]

    {{:ok, :waiting, loop}, script} = run_loop(root, ["c"], steps)
    {root, loop, script, Enum.find(runs(loop), &(&1.state == :waiting))}
  end

  defp land!(root, path) do
    write!(root, path, path)
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "land #{path}"])
    git!(root, ["rev-parse", "HEAD"])
  end

  defp mirror!(dir, root) do
    remote = Path.join(dir, "mirror.git")
    git!(dir, ["init", "-q", "--bare", "-b", "main", remote])
    git!(root, ["remote", "add", "origin", remote])
    git!(root, ["push", "-q", "origin", "main"])
    remote
  end

  defp answer(root, run, script) do
    Runner.answer(root, String.slice(run.id, 0, 8), "bring main into the branch",
      agent: ScriptedAgent,
      agent_opts: [script: script],
      check: fn d, _g, _b, _o -> check(d) end
    )
  end

  describe "coding-loop/FR-805" do
    @tag scenario: "coding-loop/FR-805/S1"
    test "a checkout with only the mirror ref gets the base", %{dir: dir} do
      {root, loop, script, run} = parked!(dir)
      mirror!(dir, root)
      land!(root, "lib/one.ex")
      landed = land!(root, "lib/two.ex")
      git!(root, ["push", "-q", "origin", "main"])
      git!(root, ["checkout", "-q", "--detach"])
      git!(root, ["branch", "-q", "-D", "main"])

      assert Git.commit(root, "main") == nil
      assert {:ok, _} = answer(root, run, script)

      assert [%{data: %{"base" => "origin/main", "commit" => ^landed}}] =
               events(loop, "base_merged")

      assert git!(worktree(loop), ["log", "--format=%H"]) =~ landed
    end

    @tag scenario: "coding-loop/FR-805/S1"
    test "the mirror wins over a stale local branch", %{dir: dir} do
      {root, loop, script, run} = parked!(dir)
      mirror!(dir, root)
      landed = land!(root, "lib/one.ex")
      git!(root, ["push", "-q", "origin", "main"])
      git!(root, ["checkout", "-q", "--detach"])
      git!(root, ["branch", "-q", "-f", "main", "HEAD~1"])

      assert {:ok, _} = answer(root, run, script)

      assert [%{data: %{"base" => "origin/main", "commit" => ^landed}}] =
               events(loop, "base_merged")
    end

    @tag scenario: "coding-loop/FR-805/S2"
    test "a local branch still works", %{dir: dir} do
      {root, loop, script, run} = parked!(dir)
      landed = land!(root, "lib/one.ex")

      assert {:ok, _} = answer(root, run, script)

      assert [%{data: %{"base" => "main", "commit" => ^landed}}] = events(loop, "base_merged")
    end
  end
end
