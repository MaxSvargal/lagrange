defmodule Lagrange.Loop.LoadAdmissionTest do
  # protects: a new turn waits only on swap growth on this machine; neither the
  # load the checks make nor busy check seats hold it; status names what holds
  # the turn, and the turn starts once the swap stops growing.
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

  defp wake(turn), do: send(turn.pid, :tick)

  defp waited_two_reads(turn) do
    assert_receive :load_read, 5_000
    wake(turn)
    assert_receive :load_read, 5_000
  end

  @idle %{load: 1.0, cores: 4, steal: 0.0, swapped: 0}

  @tag scenario: "coding-loop/FR-1922/S1"
  test "a machine loaded over its cores still starts a turn", %{dir: dir} do
    profile = profile!(dir)
    {_agent, reader} = reading!(%{@idle | load: 5.0})

    turn = start(profile, dir, reader)

    assert_receive :turn_started, 5_000
    assert {:ok, _} = Task.await(turn, 5_000)
    refute Status.report(dir) =~ "waiting: load"
  end

  @tag scenario: "coding-loop/FR-1922/S1"
  test "the turn starts when the swap stops growing, whatever the load", %{dir: dir} do
    profile = profile!(dir)
    {agent, reader} = reading!(%{@idle | load: 9.5, swapped: 3})

    turn = start(profile, dir, reader)
    waited_two_reads(turn)
    refute_received :turn_started

    Agent.update(agent, &%{&1 | swapped: 0})
    wake(turn)

    assert_receive :turn_started, 5_000
    assert {:ok, _} = Task.await(turn, 5_000)
    refute Status.report(dir) =~ "pages swapped out"
  end

  @tag scenario: "coding-loop/FR-1922/S1"
  test "swap growth stops starts", %{dir: dir} do
    profile = profile!(dir)
    {agent, reader} = reading!(%{@idle | swapped: 12})

    turn = start(profile, dir, reader)
    waited_two_reads(turn)

    refute_received :turn_started
    assert Status.report(dir) =~ "waiting: 12 pages swapped out in 1 s"

    Agent.update(agent, &%{&1 | swapped: 0})
    wake(turn)
    assert_receive :turn_started, 5_000
    assert {:ok, _} = Task.await(turn, 5_000)
  end

  @tag scenario: "coding-loop/FR-1922/S3"
  test "swapped pages hold a turn only while memory pressure shows the host pages" do
    reading = fn some ->
      [load_reader: fn -> %{@idle | swapped: 1416} |> Map.put(:mem_some, some) end]
    end

    assert Room.check(reading.(1.26)) == :ok
    assert Room.check(reading.(4.99)) == :ok

    for some <- [5.0, 12.4, nil] do
      assert Room.check(reading.(some)) == {:wait, "waiting: 1416 pages swapped out in 1 s"}
    end
  end

  @tag scenario: "coding-loop/FR-1922/S2"
  test "the room asks no check seat and reads no load" do
    assert Room.check(load_reader: fn -> @idle end) == :ok
    assert Room.check(load_reader: fn -> %{@idle | load: 64.0, steal: 0.0} end) == :ok

    assert {:wait, "waiting: 2 pages swapped out in 1 s"} =
             Room.check(load_reader: fn -> %{@idle | load: 0.5, swapped: 2} end)
  end
end
