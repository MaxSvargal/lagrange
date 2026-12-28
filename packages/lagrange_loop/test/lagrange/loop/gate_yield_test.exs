defmodule Lagrange.Loop.GateYieldTest do
  # protects: a light gate check waits while a heavy run is on the machine
  # and the load is over the halved bound, starts once the load falls, waits
  # at most its limit, and a heavy or remote check never waits
  # (`coding-loop/FR-673`); a proof unit of any account on the host counts
  # as a running proof (`coding-loop/FR-413`).
  use ExUnit.Case, async: true

  import ExUnit.CaptureIO

  alias Lagrange.Loop.{Gate, HostProfile}

  defp reading!(reading) do
    {:ok, agent} = Agent.start_link(fn -> reading end)
    {agent, fn -> Agent.get(agent, & &1) end}
  end

  defp check do
    test = self()

    fn _dir, gate, _base, opts ->
      if yield = opts[:yield], do: yield.()
      send(test, {:checked, gate, opts[:host]})
      %{passed: true}
    end
  end

  # A sleep that reports each wait and returns at once.
  defp sleep do
    test = self()
    fn ms -> send(test, {:slept, ms}) end
  end

  # A sleep that reports each wait and returns once the test says so.
  defp held_sleep do
    test = self()

    fn ms ->
      send(test, {:slept, ms, self()})

      receive do
        :tick -> :ok
      end
    end
  end

  defp run(yielding, gate, opts \\ []) do
    Task.async(fn ->
      {result, _out} = with_io(fn -> yielding.("wt", gate, "main", opts) end)
      result
    end)
  end

  @tag scenario: "coding-loop/FR-673/S1"
  test "a light check waits for the heavy run's load and starts once it falls" do
    {agent, reader} = reading!(%{load: 5.0, cores: 4, proof: true})
    yielding = Gate.yielding(check(), 2.0, reader: reader, sleep: held_sleep())

    task = run(yielding, "precommit")
    assert_receive {:slept, 60_000, sleeper}, 5_000
    refute_received {:checked, _, _}

    send(sleeper, :tick)
    assert_receive {:slept, 60_000, sleeper}, 5_000
    refute_received {:checked, _, _}

    Agent.update(agent, &%{&1 | load: 3.0})
    send(sleeper, :tick)

    assert %{passed: true} = Task.await(task, 5_000)
    assert_received {:checked, "precommit", nil}
  end

  @tag scenario: "coding-loop/FR-673/S2"
  test "with no heavy run on the machine a light check starts at any load" do
    {_agent, reader} = reading!(%{load: 50.0, cores: 4, proof: false})
    yielding = Gate.yielding(check(), 2.0, reader: reader, sleep: sleep())

    assert %{passed: true} = Task.await(run(yielding, "precommit"), 5_000)
    assert_received {:checked, "precommit", nil}
    refute_received {:slept, _}
  end

  @tag scenario: "coding-loop/FR-673/S2"
  test "an aged heavy run holds a light check like a proof" do
    {agent, reader} =
      reading!(%{load: 5.0, cores: 4, proof: false, aged: %{"id" => "q1", "waited" => 950}})

    yielding = Gate.yielding(check(), 2.0, reader: reader, sleep: held_sleep())

    task = run(yielding, "precommit")
    assert_receive {:slept, 60_000, sleeper}, 5_000
    refute_received {:checked, _, _}

    Agent.update(agent, &%{&1 | aged: nil})
    send(sleeper, :tick)

    assert %{passed: true} = Task.await(task, 5_000)
  end

  @tag scenario: "coding-loop/FR-673/S3"
  test "a light check waits at most its limit, then starts over the bound" do
    {_agent, reader} = reading!(%{load: 40.0, cores: 16, proof: true})

    yielding =
      Gate.yielding(check(), 2.0, reader: reader, sleep: sleep(), limit_ms: :timer.minutes(30))

    assert %{passed: true} = Task.await(run(yielding, "precommit"), 5_000)
    assert_received {:checked, "precommit", nil}

    for _ <- 1..30, do: assert_received({:slept, 60_000})
    refute_received {:slept, _}
  end

  @tag scenario: "coding-loop/FR-673/S4"
  test "a heavy check, a remote check and a loop with no bound never wait" do
    {_agent, reader} = reading!(%{load: 40.0, cores: 16, proof: true})

    yielding = Gate.yielding(check(), 2.0, reader: reader, sleep: sleep())
    assert %{passed: true} = Task.await(run(yielding, "prepush"), 5_000)
    assert_received {:checked, "prepush", nil}

    assert %{passed: true} = Task.await(run(yielding, "precommit", host: "dev1@h"), 5_000)
    assert_received {:checked, "precommit", "dev1@h"}

    unbound = Gate.yielding(check(), nil, reader: reader, sleep: sleep())
    assert %{passed: true} = Task.await(run(unbound, "precommit"), 5_000)

    refute_received {:slept, _}
  end

  @tag scenario: "coding-loop/FR-413/S2"
  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  test "a proof unit of another account on the host is a running proof", %{tmp_dir: dir} do
    cgroup = Path.join(dir, "cgroup")
    users = Path.join(cgroup, "user.slice")

    File.mkdir_p!(Path.join(users, "user-1000.slice/user@1000.service/app.slice/x.service"))
    File.mkdir_p!(Path.join(users, "user-1001.slice/user@1001.service/app.slice/y.service"))
    refute HostProfile.proof_unit?(cgroup)

    File.mkdir_p!(
      Path.join(
        users,
        "user-1000.slice/user@1000.service/prepush.slice/lagrange-prepush-1a.service"
      )
    )

    assert HostProfile.proof_unit?(cgroup)
  end

  # The invariant: a loop VM with few schedulers still holds the machine's load
  # against the machine's cores.
  @tag scenario: "coding-loop/FR-673/S1"
  test "the host reading gives the machine's cores, not this VM's schedulers" do
    Gatehouse.Config.put_scoped(:env, %{"GATEHOUSE_SEAT_CPUS" => "4096"})

    assert HostProfile.reading().cores == 4096
  end
end
