# protects: coding-loop/FR-2237 an answer to a run whose worktree lay under another host's slot root takes a slot of this host's pool from the kept work, else ends the run abandoned with its keys given back; coding-loop/FR-2239 stop --release frees a loop that ended waiting. Plain ExUnit: each scenario is one run through git, the store and the runner, with no input space to derive or sweep.
defmodule FreeAWaitingRunWhoseHostIsGoneTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Runner, Stop}
  alias Lagrange.Loop.Store.{Item, Lease, Loop, TaskRun}

  require Ash.Query

  @scr "openspec/changes/c/scr/001-why.md"
  @gone "/nonexistent-retired-host/_loop/slots/repo-0000/1"

  defp parked!(dir) do
    test = self()

    root =
      repo!(dir, %{"c" => %{tasks: tasks(["2.1 Edit `lib/a.ex`", "2.2 Edit `lib/b.ex`"])}},
        gate_default: true
      )

    seen = fn req ->
      send(test, {:turn, req.cwd, File.read(Path.join(req.cwd, "lib/b.ex"))})
    end

    {{:ok, :waiting, loop}, script} =
      run_loop(root, ["c"], [
        %{write: %{"lib/a.ex" => "a"}},
        %{write: %{"lib/b.ex" => "wip", @scr => "evidence"}},
        %{run: seen, write: %{"lib/b.ex" => "b"}}
      ])

    run = Enum.find(runs(loop), &(&1.state == :waiting))
    File.rm_rf!(worktree(loop))
    loop = Ash.update!(loop, %{worktree: @gone}, action: :place)
    {root, loop, script, run}
  end

  defp answer(root, run, script, pool) do
    Runner.answer(root, String.slice(run.id, 0, 8), "use the sku",
      agent: ScriptedAgent,
      agent_opts: [script: script],
      check: fn d, _, _, _ -> check(d) end,
      prepare: false,
      slots: pool
    )
  end

  defp pool(dir), do: %{dir: Path.join(dir, "slots/repo-0000"), size: 1, warm: nil}

  defp open_asks(run),
    do:
      Item
      |> Ash.Query.filter(target == ^("ask:" <> run.id) and is_nil(closed_at))
      |> Ash.read!()

  defp keys(loop), do: Lease |> Ash.Query.filter(loop_id == ^loop.id) |> Ash.read!()

  @tag scenario: "coding-loop/FR-2237/S1"
  test "an answer re-homes a run whose slot root is another host's", %{dir: dir} do
    {root, loop, script, run} = parked!(dir)
    pool = pool(dir)

    assert {:ok, :converged} = answer(root, run, script, pool)

    slot = Path.join(pool.dir, "1")
    assert_received {:turn, ^slot, {:ok, "wip"}}
    assert Ash.get!(Loop, loop.id).worktree == slot
    assert [event] = events(loop, "worktree_restored")
    assert %{"rehomed_from" => @gone, "worktree" => ^slot, "slot" => true} = event.data
  end

  @tag scenario: "coding-loop/FR-2237/S2"
  test "an answer abandons a run whose kept work is gone too", %{dir: dir} do
    {root, loop, script, run} = parked!(dir)
    git!(root, ["update-ref", "-d", run.ref])

    assert {:ok, :abandoned} = answer(root, run, script, pool(dir))

    refute_received {:turn, _, _}
    assert %{state: :abandoned, ask: "abandoned: " <> reason} = Ash.get!(TaskRun, run.id)
    assert reason =~ @gone
    assert reason =~ run.ref
    assert open_asks(run) == []
    assert keys(loop) == []
    assert Ash.get!(Loop, loop.id).outcome == :abandoned
    assert [_] = events(loop, "abandoned")
  end

  @tag scenario: "coding-loop/FR-2239/S1"
  test "stop --release frees a loop that ended waiting", %{dir: dir} do
    {root, loop, _script, run} = parked!(dir)
    short = String.slice(loop.id, 0, 8)

    assert {:ok, stopped} = Stop.run(root, short, release: true, reason: "host retired")

    assert stopped.outcome == :stopped
    assert %{state: :abandoned, ask: ask} = Ash.get!(TaskRun, run.id)
    assert ask == "abandoned: answered by stop by person: host retired"
    assert open_asks(run) == []
    assert keys(loop) == []
    assert [%{data: %{"command" => "stop"}}] = events(loop, "intervention")
  end

  @tag scenario: "coding-loop/FR-2239/S2"
  test "stop without --release leaves a loop that ended waiting", %{dir: dir} do
    {root, loop, _script, run} = parked!(dir)

    assert {:error, text} = Stop.run(root, String.slice(loop.id, 0, 8), [])

    assert text =~ "already ended waiting"
    assert Ash.get!(TaskRun, run.id).state == :waiting
    assert keys(loop) != []
  end
end
