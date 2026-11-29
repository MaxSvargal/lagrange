defmodule Lagrange.Loop.LoadAdmissionTest do
  # protects: a new turn starts only while the servers have room: this
  # machine's load under its cores with no swap growth, and the check seats
  # under 90% busy; status names what holds the turn, the turn starts once
  # there is room, and a seat that does not answer holds nothing.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Accounts, HostProfile, Room, Status}

  defp profile!(dir) do
    path = Path.join(dir, "loop_host.exs")
    File.write!(path, inspect(root: Path.join(dir, "host_root")))
    {:ok, profile} = HostProfile.load(dir, %{"LAGRANGE_LOOP_HOST" => path})
    profile
  end

  defp request(dir),
    do: %{
      prompt: "p",
      system: "s",
      settings: "{}",
      cwd: dir,
      model: [model: "haiku"],
      resume: nil,
      schema: %{},
      env: [],
      on_call: fn _, _ -> :cont end
    }

  defp reading!(reading) do
    test = self()
    {:ok, agent} = Agent.start_link(fn -> reading end)

    reader = fn ->
      send(test, :load_read)
      Agent.get(agent, & &1)
    end

    {agent, reader}
  end

  defp start(profile, dir, reader, ci) do
    test = self()

    Task.async(fn ->
      Accounts.turn(
        request(dir),
        fn _ ->
          send(test, :turn_started)
          {:ok, %{events: []}}
        end,
        pool: Accounts.pool(profile),
        machine: {HostProfile.turns_dir(profile), 4},
        waiting: fn -> :ok end,
        limit_wait: 60,
        notify: fn _ -> :ok end,
        load_reader: reader,
        ci_reader: fn -> Agent.get(ci, & &1) end,
        sleep: fn _ ->
          receive do
            :tick -> :ok
          end
        end
      )
    end)
  end

  defp ci!(reports) do
    {:ok, agent} = Agent.start_link(fn -> reports end)
    agent
  end

  defp wake(turn), do: send(turn.pid, :tick)

  defp waited_two_reads(turn) do
    assert_receive :load_read, 5_000
    wake(turn)
    assert_receive :load_read, 5_000
  end

  @idle %{load: 1.0, cores: 4, steal: 0.0, swapped: 0}

  @tag scenario: "coding-loop/FR-1922/S1"
  test "an overloaded machine stops starts, with no turn running too", %{dir: dir} do
    profile = profile!(dir)
    {_agent, reader} = reading!(%{@idle | load: 5.0})

    turn = start(profile, dir, reader, ci!([]))
    waited_two_reads(turn)

    refute_received :turn_started
    assert Status.report(dir) =~ "waiting: load 5 over 4 cores"
    Task.shutdown(turn, :brutal_kill)
  end

  @tag scenario: "coding-loop/FR-412/S2"
  test "the turn starts when the load falls", %{dir: dir} do
    profile = profile!(dir)
    {agent, reader} = reading!(%{@idle | load: 9.5})

    turn = start(profile, dir, reader, ci!([]))
    waited_two_reads(turn)
    refute_received :turn_started

    Agent.update(agent, &%{&1 | load: 3.0})
    wake(turn)

    assert_receive :turn_started, 5_000
    assert {:ok, _} = Task.await(turn, 5_000)
    refute Status.report(dir) =~ "waiting: load"
  end

  @tag scenario: "coding-loop/FR-1922/S1"
  test "swap growth stops starts", %{dir: dir} do
    profile = profile!(dir)
    {agent, reader} = reading!(%{@idle | swapped: 12})

    turn = start(profile, dir, reader, ci!([]))
    waited_two_reads(turn)

    refute_received :turn_started
    assert Status.report(dir) =~ "waiting: 12 pages swapped out in 1 s"

    Agent.update(agent, &%{&1 | swapped: 0})
    wake(turn)
    assert_receive :turn_started, 5_000
    assert {:ok, _} = Task.await(turn, 5_000)
  end

  @tag scenario: "coding-loop/FR-1922/S2"
  test "check seats at 90% busy stop starts until they fall under it", %{dir: dir} do
    profile = profile!(dir)
    {_agent, reader} = reading!(@idle)
    ci = ci!([%{"seat" => "ci-a", "cpus" => 64, "load" => 58.0}])

    turn = start(profile, dir, reader, ci)
    waited_two_reads(turn)

    refute_received :turn_started
    assert Status.report(dir) =~ "waiting: checks 91% busy on ci-a (load 58 of 64 CPUs)"

    Agent.update(ci, fn _ -> [%{"seat" => "ci-a", "cpus" => 64, "load" => 40.0}] end)
    wake(turn)

    assert_receive :turn_started, 5_000
    assert {:ok, _} = Task.await(turn, 5_000)
  end

  @tag scenario: "coding-loop/FR-1922/S2"
  test "a seat that does not answer holds nothing" do
    assert Room.check(load_reader: fn -> @idle end, ci_reader: fn -> [] end) == :ok

    assert Room.check(
             load_reader: fn -> @idle end,
             ci_reader: fn -> [%{"seat" => "ci-a", "cpus" => 64, "load" => 57.0}] end
           ) == :ok
  end

  @tag scenario: "coding-loop/FR-1922/S1"
  test "the machine's load is net of stolen time" do
    assert {:wait, "waiting: load 4.2 over 4 cores"} =
             Room.check(
               load_reader: fn -> %{@idle | load: 6.0, steal: 0.3} end,
               ci_reader: fn -> [] end
             )

    assert Room.check(
             load_reader: fn -> %{@idle | load: 6.0, steal: 0.5} end,
             ci_reader: fn -> [] end
           ) ==
             :ok
  end
end
