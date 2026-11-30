defmodule Lagrange.Loop.LoadAdmissionStealTest do
  # protects: coding-loop/FR-523 the load bound of a new coder turn reads the
  # one-minute load net of the CPU time stolen by the hypervisor since the
  # previous reading (0 with no steal column), against the machine's cores.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Accounts, HostProfile, Status, TurnSlots}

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

  defp start(profile, dir, reader) do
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
        sleep: fn _ ->
          receive do
            :tick -> :ok
          end
        end
      )
    end)
  end

  defp waited_two_reads(turn) do
    assert_receive :load_read, 5_000
    send(turn.pid, :tick)
    assert_receive :load_read, 5_000
  end

  @tag scenario: "coding-loop/FR-523/S1"
  test "coding-loop/FR-523/S1 stolen time does not hold a turn", %{dir: dir} do
    profile = profile!(dir)
    TurnSlots.take(HostProfile.turns_dir(profile), nil)
    {agent, reader} = reading!(%{load: 30.0, cores: 16, proof: false, steal: 0.4})

    turn = start(profile, dir, reader)
    waited_two_reads(turn)

    refute_received :turn_started
    assert Status.report(dir) =~ "waiting: load 18 over 16"

    Agent.update(agent, &%{&1 | steal: 0.5})
    send(turn.pid, :tick)

    assert_receive :turn_started, 5_000
    assert {:ok, _} = Task.await(turn, 5_000)
  end

  @tag scenario: "coding-loop/FR-523/S1"
  test "coding-loop/FR-523/S1 steal is the stolen share of the CPU time between two reads" do
    before = "cpu  100 0 100 700 0 0 0 100 0 0\ncpu0 1 0 0 0\n"
    later = "cpu  200 0 200 1100 0 0 0 500 0 0\ncpu0 1 0 0 0\n"

    assert HostProfile.steal(before, later) == 0.4
    assert HostProfile.steal(nil, later) == 0.25

    old = "cpu  100 0 100 700 0 0 0\n"
    assert HostProfile.steal(old, "cpu  200 0 200 1300 0 0 0\n") == 0.0
    assert HostProfile.steal(nil, nil) == 0.0
  end

  @tag scenario: "coding-loop/FR-523/S2"
  test "coding-loop/FR-523/S2 the host profile sets load_per_core, which bounds no turn", %{
    dir: dir
  } do
    path = Path.join(dir, "loop_host.exs")
    File.write!(path, "[root: #{inspect(Path.join(dir, "host_root"))}, load_per_core: 3.0]")
    {:ok, profile} = HostProfile.load(dir, %{"LAGRANGE_LOOP_HOST" => path})
    config = HostProfile.on_host(profile, load_per_core: 2.0)

    assert config[:load_per_core] == 3.0
    assert HostProfile.budgets(profile, config).load_per_core.source == "profile"

    TurnSlots.take(HostProfile.turns_dir(profile), nil)
    {_agent, reader} = reading!(%{load: 13.0, cores: 4, proof: false, steal: 0.0})

    turn = start(profile, dir, reader)
    waited_two_reads(turn)

    refute_received :turn_started
    assert Status.report(dir) =~ "waiting: load 13 over 4 cores"
    Task.shutdown(turn, :brutal_kill)
  end
end
