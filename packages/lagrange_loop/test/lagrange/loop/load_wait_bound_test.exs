defmodule Lagrange.Loop.LoadWaitBoundTest do
  # protects: a turn held by the load bound records a turn_waiting event when the wait
  # starts and each half hour (coding-loop/FR-884), and past load_wait ends its run
  # waiting on the load hold with no ask; the watch starts it again once the hold
  # lifts (coding-loop/FR-885).
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Blocked, HostProfile, Inbox}
  alias Lagrange.Loop.Store.TaskRun

  @over %{load: 44.0, cores: 32, steal: 0.0, swapped: 0}

  defp profile!(dir) do
    path = Path.join(dir, "loop_host.exs")
    File.write!(path, inspect(root: Path.join(dir, "host_root")))
    {:ok, profile} = HostProfile.load(dir, %{"LAGRANGE_LOOP_HOST" => path})
    profile
  end

  # A clock that moves only when a waiter sleeps, by the time it sleeps, under a
  # load reader that stays over the bound.
  defp waits do
    {:ok, clock} = Agent.start_link(fn -> 0 end)

    [
      clock: fn -> Agent.get(clock, & &1) end,
      sleep: fn ms -> Agent.update(clock, &(&1 + ms)) end,
      load_reader: fn -> @over end,
      ci_reader: fn -> [] end
    ]
  end

  defp held_run(dir, load_wait) do
    root =
      repo!(dir, %{"c" => planned("status: approved\n", %{tasks: tasks(["1.1 One"])})},
        config: "[load_wait: #{load_wait}]"
      )

    profile = profile!(dir)

    {{:ok, :waiting, loop}, _} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}], profile: profile, waits: waits())

    {root, profile, loop}
  end

  defp load_waiting(loop),
    do: Enum.filter(events(loop, "turn_waiting"), &(&1.data["source"] == "load"))

  @tag scenario: "coding-loop/FR-884/S1"
  test "coding-loop/FR-884/S1 the first refusal and each half hour are recorded", %{dir: dir} do
    {_root, _profile, loop} = held_run(dir, 65 * 60)

    waiting = load_waiting(loop)
    assert length(waiting) == 3
    assert Enum.all?(waiting, &(&1.data["reason"] =~ "waiting: load 44 over 32 cores"))
  end

  @tag scenario: "coding-loop/FR-885/S1"
  test "coding-loop/FR-885/S1 a long load wait ends the run without an ask", %{dir: dir} do
    {root, profile, loop} = held_run(dir, 60)
    hold = "load:" <> HostProfile.turns_dir(profile)

    [run] = runs(loop)
    assert {run.task, run.state, run.ask} == {"1.1", :waiting, nil}
    assert Inbox.items(root) == []
    assert Inbox.entries(root, []) == []

    assert [%{data: %{"on" => "load", "waited_ms" => waited}}] = events(loop, "wait_ran_out")
    assert waited >= 60_000

    assert [%{data: %{"reason" => "load", "hold" => ^hold, "ref" => ref}}] =
             Enum.filter(events(loop, "verdict"), &(&1.data["verdict"] == "held"))

    assert is_binary(ref)
    assert [{%{id: id}, %{"hold" => ^hold}}] = Blocked.held(root)
    assert id == run.id
  end

  @tag scenario: "coding-loop/FR-885/S2"
  test "coding-loop/FR-885/S2 the watch restarts the run when the hold lifts", %{dir: dir} do
    {root, profile, loop} = held_run(dir, 60)
    [run] = runs(loop)
    hold = "load:" <> HostProfile.turns_dir(profile)

    tick(root)

    assert Ash.get!(TaskRun, run.id).ask == "withdrawn: the hold #{hold} lifted"
    assert Blocked.held(root) == []
    assert_received {:started, "code", ["c"], opts}
    assert %{"c" => branch} = opts[:from]
    assert is_binary(branch)
    assert Enum.all?(Inbox.items(root), &(&1.kind != "ask" and is_nil(&1.decided_by)))
    assert Enum.filter(Inbox.entries(root, []), &(&1.change == "c")) == []
  end
end
