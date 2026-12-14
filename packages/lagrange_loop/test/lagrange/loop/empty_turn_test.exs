# protects: coding-loop/FR-2048, a turn the agent never ran is a harness fault retried once in a fresh session, never a stall
defmodule Lagrange.Loop.EmptyTurnTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Inbox, Runner}

  defmodule ExitingAgent do
    @moduledoc false
    @behaviour Lagrange.Loop.Agent

    @impl true
    def auth_status(_opts), do: :ok

    @impl true
    def turn(request, opts) do
      send(opts[:test], {:called, request.resume})

      {:error,
       {:agent_exit, 1,
        inspect([
          "Waiting for lock on the build directory\n** (Mix) Can't continue due to errors on dependencies\n"
        ])}}
    end
  end

  @empty %{calls: [], cost: 0, note: :none}

  defp parked!(root, change) do
    {{:ok, :waiting, loop}, script} =
      run_loop(root, [change], [
        %{
          write: %{
            "lib/#{change}.ex" => "wip",
            "openspec/changes/#{change}/scr/001-why.md" => "e"
          }
        }
      ])

    {loop, script, Enum.find(runs(loop), &(&1.state == :waiting))}
  end

  defp root!(dir, changes \\ ["c"]),
    do: repo!(dir, Map.new(changes, &{&1, %{tasks: tasks(["2.1 Edit `lib/#{&1}.ex`"])}}))

  defp answer(root, run, opts) do
    Runner.answer(
      root,
      String.slice(run.id, 0, 8),
      "go on",
      [check: fn d, _, _, _ -> check(d) end] ++ opts
    )
  end

  defp scripted(script, steps) do
    Elixir.Agent.update(script, &%{&1 | steps: steps})
    [agent: ScriptedAgent, agent_opts: [script: script]]
  end

  defp verdicts(loop), do: for(e <- events(loop, "verdict"), do: e.data["verdict"])

  defp empty_alerts(root), do: for(i <- Inbox.rows(root), i.key =~ "empty_turn:", do: i)

  @tag scenario: "coding-loop/FR-2048/S1"
  test "an empty resumed turn retries once in a fresh session from the handoff", %{dir: dir} do
    root = root!(dir)
    {loop, script, parked} = parked!(root, "c")

    assert {:ok, :converged} =
             answer(
               root,
               parked,
               scripted(script, [@empty, %{write: %{"lib/app.ex" => "edited"}}])
             )

    assert [%{data: %{"class" => "empty_turn", "session" => session}}] =
             events(loop, "harness_fault")

    assert session == parked.session_id
    refute "stalled" in verdicts(loop)
    [_first, resumed, fresh] = ScriptedAgent.requests(script)
    assert resumed.resume == parked.session_id
    assert fresh.resume == nil
    assert fresh.prompt =~ "## Handoff"
    assert fresh.prompt =~ "go on"
  end

  @tag scenario: "coding-loop/FR-2048/S1"
  test "a turn that called tools with no output text is not empty", %{dir: dir} do
    root = root!(dir)
    {loop, script, parked} = parked!(root, "c")
    tools = %{calls: [{%{input: 1000, output: 0}, ["Read"]}], cost: 0}

    assert {:ok, :converged} = answer(root, parked, scripted(script, [tools]))
    assert events(loop, "harness_fault") == []
    assert length(ScriptedAgent.requests(script)) == 2
  end

  @tag scenario: "coding-loop/FR-2048/S2"
  test "two empty turns park each run on the harness ask and open one alert per host",
       %{dir: dir} do
    root = root!(dir, ["c", "d"])
    {:ok, host} = :inet.gethostname()

    for change <- ["c", "d"] do
      {loop, script, parked} = parked!(root, change)
      third = %{write: %{"lib/app.ex" => "never"}}

      assert {:ok, :waiting} = answer(root, parked, scripted(script, [@empty, @empty, third]))
      assert ScriptedAgent.left(script) == [third]
      [run] = runs(loop)
      assert run.state == :waiting
      assert run.ask =~ ~r/^the agent did not run/
      assert run.session_id == nil
      refute "stalled" in verdicts(loop)
    end

    assert [%{kind: "alert", reason: reason}] = empty_alerts(root)
    assert reason =~ to_string(host)
    assert reason =~ "empty_turn"
  end

  @tag scenario: "coding-loop/FR-2048/S3"
  test "a delivery that exits before the agent answers is the same fault", %{dir: dir} do
    root = root!(dir)
    {loop, _script, parked} = parked!(root, "c")

    assert {:ok, :waiting} =
             answer(root, parked, agent: ExitingAgent, agent_opts: [test: self()])

    assert_received {:called, resumed} when resumed == parked.session_id
    assert_received {:called, nil}
    faults = events(loop, "harness_fault")
    assert [_, _] = faults

    for f <- faults do
      assert f.data["class"] == "empty_turn"
      assert f.data["error"] =~ "** (Mix) Can't continue due to errors on dependencies"
    end

    refute "stalled" in verdicts(loop)
  end
end
