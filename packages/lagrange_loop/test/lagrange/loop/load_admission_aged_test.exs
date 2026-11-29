defmodule Lagrange.Loop.LoadAdmissionAgedTest do
  # protects: coding-loop/FR-605 and coding-loop/FR-1922: the aged heavy run is read, a
  # stale publication is ignored, and neither an aged run nor a proof lowers the room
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

  defp running_turn!(profile), do: TurnSlots.take(HostProfile.turns_dir(profile), nil)

  defp waited_two_reads(turn) do
    assert_receive :load_read, 5_000
    send(turn.pid, :tick)
    assert_receive :load_read, 5_000
  end

  # An aged run as `queue-*/aged.json` publishes it, refreshed `ago` seconds back.
  defp publish(dir, ago) do
    queue = Path.join(dir, "state/gatehouse/queue-47047")
    File.mkdir_p!(queue)
    now = System.os_time(:second)

    File.write!(
      Path.join(queue, "aged.json"),
      JSON.encode!(%{"id" => "r7", "load_wait_since" => now - 1000, "refreshed" => now - ago})
    )

    Path.join(dir, "state")
  end

  @aged %{"id" => "r7", "waited" => 1000}

  @tag scenario: "coding-loop/FR-1922/S1"
  test "an aged run does not lower the room: a load over the cores holds the turn", %{dir: dir} do
    profile = profile!(dir)
    running_turn!(profile)
    {agent, reader} = reading!(%{load: 20.0, cores: 16, proof: false, aged: @aged})

    turn = start(profile, dir, reader)
    waited_two_reads(turn)

    refute_received :turn_started
    report = Status.report(dir)
    assert report =~ "waiting: load 20 over 16 cores"
    refute report =~ "heavy run r7"

    Agent.update(agent, &%{&1 | load: 12.0})
    send(turn.pid, :tick)

    assert_receive :turn_started, 5_000
    assert {:ok, _} = Task.await(turn, 5_000)
    refute Status.report(dir) =~ "waiting: load"
  end

  @tag scenario: "coding-loop/FR-1922/S1"
  test "with an aged run under the cores the turn starts", %{dir: dir} do
    profile = profile!(dir)
    running_turn!(profile)
    {_agent, reader} = reading!(%{load: 12.0, cores: 16, proof: false, aged: @aged})

    turn = start(profile, dir, reader)

    assert_receive :turn_started, 5_000
    assert {:ok, _} = Task.await(turn, 5_000)
    refute Status.report(dir) =~ "waiting: load"
  end

  @tag scenario: "coding-loop/FR-605/S3"
  test "a stale publication is ignored", %{dir: dir} do
    profile = profile!(dir)
    running_turn!(profile)
    assert %{"id" => "r7"} = HostProfile.aged(publish(dir, 5))
    aged = HostProfile.aged(publish(dir, 90))
    assert aged == nil

    {_agent, reader} = reading!(%{load: 12.0, cores: 16, proof: false, aged: aged})
    turn = start(profile, dir, reader)

    assert_receive :turn_started, 5_000
    assert {:ok, _} = Task.await(turn, 5_000)
  end

  @tag scenario: "coding-loop/FR-1922/S1"
  test "a proof and an aged run do not halve the room", %{dir: dir} do
    profile = profile!(dir)
    running_turn!(profile)
    {_agent, reader} = reading!(%{load: 12.0, cores: 16, proof: true, aged: @aged})

    # Room up to 16 cores: neither the proof nor the aged run halves it to 8.
    turn = start(profile, dir, reader)
    assert_receive :turn_started, 5_000
    assert {:ok, _} = Task.await(turn, 5_000)
    refute Status.report(dir) =~ "waiting: load"
  end
end
