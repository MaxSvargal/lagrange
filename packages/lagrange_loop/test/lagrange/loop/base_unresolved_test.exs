# protects: coding-loop/FR-806 a base that cannot be resolved is reported
defmodule Lagrange.Loop.BaseUnresolvedTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Runner

  @scr "openspec/changes/c/scr/001-needs-the-base.md"
  @ask "the base main cannot be resolved (tried origin/main, server/main, main)"

  defp drop_main!(root) do
    git!(root, ["checkout", "-q", "--detach"])
    git!(root, ["branch", "-q", "-D", "main"])
  end

  describe "coding-loop/FR-806" do
    @tag scenario: "coding-loop/FR-806/S1"
    test "a task does not start on a base that resolves nowhere", %{dir: dir} do
      root =
        repo!(dir, %{"c" => %{tasks: tasks(["1.1 Edit `lib/app.ex`", "1.2 Edit `lib/b.ex`"])}})

      test = self()

      steps = [
        %{write: %{"lib/app.ex" => "one\n"}, run: fn _ -> drop_main!(root) end},
        %{write: %{"lib/b.ex" => "two\n"}, run: fn r -> send(test, {:prompt, r.prompt}) end}
      ]

      assert {{:ok, :waiting, loop}, _script} = run_loop(root, ["c"], steps)

      assert [%{state: :waiting, ask: @ask}] = Enum.filter(runs(loop), &(&1.task == "1.2"))

      assert [%{data: %{"base" => "main", "tried" => ["origin/main", "server/main", "main"]}}] =
               events(loop, "base_unresolved")

      refute_received {:prompt, _}
    end

    @tag scenario: "coding-loop/FR-806/S2"
    test "an answer does not go on", %{dir: dir} do
      root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 Edit `lib/app.ex`"])}})
      test = self()

      steps = [
        %{write: %{"lib/app.ex" => "wip\n", @scr => "evidence: needs the base"}},
        %{write: %{"lib/app.ex" => "done\n"}, run: fn r -> send(test, {:prompt, r.prompt}) end}
      ]

      {{:ok, :waiting, loop}, script} = run_loop(root, ["c"], steps)
      run = Enum.find(runs(loop), &(&1.state == :waiting))
      drop_main!(root)

      assert {:ok, :waiting} =
               Runner.answer(root, String.slice(run.id, 0, 8), "bring main into the branch",
                 agent: ScriptedAgent,
                 agent_opts: [script: script],
                 check: fn d, _g, _b, _o -> check(d) end
               )

      assert [%{ask: @ask}] = Enum.filter(runs(loop), &(&1.id == run.id))
      assert [_] = events(loop, "base_unresolved")
      refute_received {:prompt, _}
    end
  end
end
