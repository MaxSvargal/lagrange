# protects: coding-loop/FR-668 an answer runs in its loop's recorded slot only while no other run of the loop holds it, else it takes a free slot and records it, and with none free it changes no held slot
defmodule Lagrange.Loop.AnswerSlotOwnerTest do
  use Lagrange.Loop.Case,
    async: false,
    reason: "sets LAGRANGE_LOOP_HOST, which the answer's host profile reads"

  alias Lagrange.Loop.{HostProfile, Runner, Slot}
  alias Lagrange.Loop.Store.TaskRun

  @scr "openspec/changes/c/scr/001-why.md"

  setup %{dir: dir} do
    profile = Path.join(dir, "loop_host.exs")
    # The second answer's turn runs inside the first one's: no load of the host holds it.
    File.write!(profile, "[slots: 2, lanes: 4, load_per_core: 1000.0]\n")
    LagrangeTestKit.Env.with_env(%{"LAGRANGE_LOOP_HOST" => profile})

    root =
      repo!(dir, %{"c" => %{tasks: tasks(["2.1 Edit `lib/a.ex`", "2.2 Edit `lib/b.ex`"])}},
        config: "[slot_wait_minutes: 1]"
      )

    {:ok, root: root, pool: HostProfile.pool(HostProfile.load!(root))}
  end

  # A loop of change `c` parked on its first run's ask, its slot returned; the
  # first run's answer turn plays `during` before it writes its file.
  defp parked!(root, pool, during) do
    {{:ok, :waiting, loop}, script} =
      run_loop(
        root,
        ["c"],
        [
          %{write: %{"lib/a.ex" => "a"}},
          %{write: %{"lib/b.ex" => "wip", @scr => "evidence"}},
          %{run: during, write: %{"lib/b.ex" => "b"}}
        ],
        slots: pool
      )

    {loop, Enum.find(runs(loop), &(&1.state == :waiting)), script}
  end

  # A second run of `loop`, parked on its own branch cut from main.
  defp second_run!(root, loop) do
    branch = "loop/c/#{String.slice(loop.id, 0, 8)}-second"
    git!(root, ["branch", branch, "main"])

    run =
      Ash.create!(
        TaskRun,
        %{loop_id: loop.id, repo_root: root, change: "c", task: "2.2", branch: branch},
        action: :start
      )

    Ash.update!(run, %{ask: "which key?"}, action: :park)
  end

  defp answer(root, run, script, opts) do
    Runner.answer(
      root,
      String.slice(run.id, 0, 8),
      "use the sku",
      [
        agent: ScriptedAgent,
        agent_opts: [script: script],
        check: fn d, _, _, _ -> check(d) end,
        prepare: false
      ] ++ opts
    )
  end

  # The state of the slot at `cwd` as the first run's turn sees it.
  defp seen(cwd),
    do:
      {cwd, git!(cwd, ["branch", "--show-current"]), File.read(Path.join(cwd, "lib/b.ex")),
       Slot.owner(cwd)}

  @tag scenario: "coding-loop/FR-668/S1"
  test "a second answer of the same loop takes a free slot, not the one the first answer runs in",
       %{root: root, pool: pool} do
    test = self()
    free = Path.join(pool.dir, "2")

    during = fn req ->
      second = second_run!(root, Ash.get!(Lagrange.Loop.Store.Loop, req_loop(req)))

      script =
        ScriptedAgent.start([
          %{
            run: fn r ->
              send(test, {:second_turn, r.cwd, git!(r.cwd, ["branch", "--show-current"])})
            end,
            write: %{"lib/b.ex" => "second"}
          }
        ])

      send(test, {:second, second, answer(root, second, script, slots: pool)})
      send(test, {:first_after, seen(req.cwd)})
    end

    {loop, run, script} = parked!(root, pool, during)
    Process.put(:answer_slot_loop, loop.id)

    assert {:ok, :converged} = answer(root, run, script, slots: pool)

    assert_received {:second, second, {:ok, :converged}}
    assert_received {:second_turn, ^free, branch}
    assert branch == second.branch
    assert_received {:first_after, {first, first_branch, {:ok, "wip"}, owner}}
    assert first != free
    assert first_branch == run.branch
    assert owner == loop.id
    assert Slot.owner(free) == nil
  end

  @tag scenario: "coding-loop/FR-668/S2"
  test "with no free slot the second answer refuses and leaves the first answer's slot as it is",
       %{root: root, pool: pool} do
    test = self()
    pool = %{pool | size: 1}

    during = fn req ->
      second = second_run!(root, Ash.get!(Lagrange.Loop.Store.Loop, req_loop(req)))
      script = ScriptedAgent.start([%{run: fn _ -> send(test, :second_turn) end}])

      send(
        test,
        {:second, second, answer(root, second, script, slots: pool, slot_waits: clock())}
      )

      send(test, {:first_after, seen(req.cwd)})
    end

    {loop, run, script} = parked!(root, pool, during)
    Process.put(:answer_slot_loop, loop.id)

    assert {:ok, :converged} = answer(root, run, script, slots: pool)

    assert_received {:second, second, {:error, text}}
    assert text =~ "no free slot of #{pool.dir}"
    refute_received :second_turn
    assert %{state: :waiting} = Ash.get!(TaskRun, second.id)
    assert_received {:first_after, {_first, first_branch, {:ok, "wip"}, owner}}
    assert first_branch == run.branch
    assert owner == loop.id
  end

  # The loop whose answer turn is running: the test's process holds it, as the
  # first run's turn runs in the test's process.
  defp req_loop(_req), do: Process.get(:answer_slot_loop)

  # A clock the wait's sleeps move: a minute passes in twelve waits of 5 s.
  defp clock do
    {:ok, now} = Elixir.Agent.start_link(fn -> 0 end)

    [
      clock: fn -> Elixir.Agent.get(now, & &1) end,
      sleep: fn ms -> Elixir.Agent.update(now, &(&1 + ms)) end
    ]
  end
end
