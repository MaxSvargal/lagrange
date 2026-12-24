# protects: coding-loop/FR-004, coding-loop/FR-364 a run never sits on an open ask holding its slot: a person's question parks its task
# and the run goes on with the change's next task, ending with its slot free and the ask open;
# a base conflict only on ignored build output merges with no ask.
defmodule Lagrange.Loop.AskMovesOnTest do
  use Lagrange.Loop.Case,
    async: false,
    reason: "sets LAGRANGE_LOOP_HOST to a profile with one slot"

  alias Lagrange.Loop.{HostProfile, Inbox, Slot}

  @question %{
    "done" => "nothing",
    "fragile" => "nothing",
    "next" => "wait",
    "blocked" => %{
      "kind" => "product_question",
      "text" => "keep or delete an expired invite",
      "evidence" => "design.md:12"
    }
  }

  setup %{dir: dir} do
    profile = Path.join(dir, "loop_host.exs")
    File.write!(profile, "[slots: 1]\n")
    LagrangeTestKit.Env.with_env(%{"LAGRANGE_LOOP_HOST" => profile})
    :ok
  end

  test "a product question parks its task, the next task runs and the slot is free", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 Edit `lib/a.ex`", "1.2 Edit `lib/b.ex`"])}})
    pool = HostProfile.pool(HostProfile.load!(root))

    {{:ok, :waiting, loop}, script} =
      run_loop(root, ["c"], [%{note: @question}, %{write: %{"lib/b.ex" => "b"}}], slots: pool)

    assert ScriptedAgent.left(script) == []
    assert [one, two] = Enum.sort_by(runs(loop), & &1.task)
    assert {one.task, one.state} == {"1.1", :waiting}
    assert one.ask =~ "product_question: keep or delete an expired invite"
    assert {two.task, two.state} == {"1.2", :converged}
    assert Slot.held(pool.dir) == []
    assert Enum.any?(Inbox.waiting(root), &(&1.id == one.id))
  end

  @tag scenario: "coding-loop/FR-364/S5"
  test "a base conflict only on ignored build output merges and the task runs", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 Edit `lib/a.ex`", "1.2 Edit `lib/b.ex`"])}})
    build = "packages/p/_build/out.beam"
    write!(root, ".gitignore", "_build/\n")
    write!(root, build, "main\n")
    git!(root, ["add", "-f", ".gitignore", build])
    git!(root, ["commit", "-q", "-m", "track build output"])

    # The hook judges a merge's staged tree, the whole base, as the task's own edits.
    hook = Path.join(root, ".git/hooks/pre-commit")
    File.mkdir_p!(Path.dirname(hook))
    File.write!(hook, "#!/bin/sh\n! git rev-parse -q --verify MERGE_HEAD >/dev/null\n")
    File.chmod!(hook, 0o755)

    untrack = fn _ ->
      git!(root, ["rm", "-q", "--cached", build])
      git!(root, ["commit", "-q", "-m", "untrack build output"])
    end

    steps = [
      %{write: %{"lib/a.ex" => "a", build => "loop\n"}, run: untrack},
      %{write: %{"lib/b.ex" => "b"}}
    ]

    {{:ok, :converged, loop}, script} = run_loop(root, ["c"], steps)

    assert ScriptedAgent.left(script) == []

    assert Enum.map(runs(loop), &{&1.task, &1.state}) == [
             {"1.1", :converged},
             {"1.2", :converged}
           ]

    assert events(loop, "base_conflict") == []
    assert [_] = events(loop, "base_merged")
    branch = "loop/c/#{String.slice(loop.id, 0, 8)}"
    assert {:error, _} = git(root, ["cat-file", "-e", "#{branch}:#{build}"])
  end
end
