defmodule Lagrange.Loop.LoadAdmissionTest do
  # protects: a new coder turn waits while the machine's one-minute load is
  # over load_per_core times its cores (half that while a proof runs), status
  # says it waits with the load and the bound, the turn starts once the load
  # falls, and with no turn running one always starts.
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
        load_per_core: 2.0,
        load_reader: reader,
        sleep: fn _ ->
          receive do
            :tick -> :ok
          end
        end
      )
    end)
  end

  defp running_turn!(profile), do: TurnSlots.take(HostProfile.turns_dir(profile), nil)

  defp wake(turn), do: send(turn.pid, :tick)

  defp waited_two_reads(turn) do
    assert_receive :load_read, 5_000
    wake(turn)
    assert_receive :load_read, 5_000
  end

  @tag scenario: "coding-loop/FR-412/S1"
  test "a turn waits for the load", %{dir: dir} do
    profile = profile!(dir)
    running_turn!(profile)
    {_agent, reader} = reading!(%{load: 9.5, cores: 4, proof: false})

    turn = start(profile, dir, reader)
    waited_two_reads(turn)

    refute_received :turn_started
    assert Status.report(dir) =~ "waiting: load 9.5 over 8"
    Task.shutdown(turn, :brutal_kill)
  end

  @tag scenario: "coding-loop/FR-412/S2"
  test "the turn starts when the load falls", %{dir: dir} do
    profile = profile!(dir)
    running_turn!(profile)
    {agent, reader} = reading!(%{load: 9.5, cores: 4, proof: false})

    turn = start(profile, dir, reader)
    waited_two_reads(turn)
    refute_received :turn_started

    Agent.update(agent, &%{&1 | load: 3.0})
    wake(turn)

    assert_receive :turn_started, 5_000
    assert {:ok, _} = Task.await(turn, 5_000)
    refute Status.report(dir) =~ "waiting: load"
  end

  @tag scenario: "coding-loop/FR-412/S3"
  test "an idle loop is never starved", %{dir: dir} do
    profile = profile!(dir)
    {_agent, reader} = reading!(%{load: 50.0, cores: 4, proof: false})

    turn = start(profile, dir, reader)

    assert_receive :turn_started, 5_000
    assert {:ok, _} = Task.await(turn, 5_000)
  end

  @tag scenario: "coding-loop/FR-413/S1"
  test "a proof halves the bound", %{dir: dir} do
    profile = profile!(dir)
    running_turn!(profile)
    {agent, reader} = reading!(%{load: 5.0, cores: 4, proof: true})

    turn = start(profile, dir, reader)
    waited_two_reads(turn)

    refute_received :turn_started
    assert Status.report(dir) =~ "waiting: load 5 over 4"

    Agent.update(agent, &%{&1 | proof: false})
    wake(turn)

    assert_receive :turn_started, 5_000
    assert {:ok, _} = Task.await(turn, 5_000)
  end
end
