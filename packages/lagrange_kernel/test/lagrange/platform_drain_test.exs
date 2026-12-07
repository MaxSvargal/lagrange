defmodule Lagrange.Platform.DrainTest do
  @moduledoc """
  A job still executing when the drain window ends is handed back to
  `available` and no longer runs here (`deployment/FR-071/S4`); the incoming
  release holds its queues until the outgoing one releases its jobs
  (`deployment/FR-071/S3`), on the old drain topic as on the new one
  (`platform/FR-274/S2`); a resumed release whose Oban restarts paused runs
  its queues again (`deployment/FR-2219/S1`).
  """
  # Sync: shared_sandbox -- the test's Oban producer reads the job through the test's sandbox connection.
  use ExUnit.Case, async: false

  alias Lagrange.Platform.TestRepo

  defmodule Blocked do
    use Oban.Worker, queue: :drain_probe

    @impl Oban.Worker
    def perform(%Oban.Job{id: id}) do
      send(Lagrange.Platform.DrainTest, {:executing, id})

      receive do
        :never -> :ok
      end
    end
  end

  @oban Lagrange.Platform.DrainTest.Oban

  setup do
    :ok = Ecto.Adapters.SQL.Sandbox.checkout(TestRepo)
    Ecto.Adapters.SQL.Sandbox.mode(TestRepo, {:shared, self()})
    on_exit(&Lagrange.Platform.Serving.reset/0)

    :ok = Supervisor.terminate_child(Lagrange.Platform, Lagrange.Platform.Drain)

    on_exit(fn ->
      {:ok, _} = Supervisor.restart_child(Lagrange.Platform, Lagrange.Platform.Drain)
    end)

    start_supervised!(
      {Oban,
       name: @oban,
       repo: TestRepo,
       queues: [drain_probe: 1],
       notifier: Oban.Notifiers.PG,
       peer: false,
       plugins: false,
       stage_interval: 50,
       testing: :disabled}
    )

    :ok
  end

  @tag subject: "deployment/FR-071/S4"
  test "a job still executing at the end of the window is handed back to available" do
    Process.register(self(), __MODULE__)

    start_supervised!(
      {Lagrange.Platform.Drain,
       oban: @oban,
       health_interval_ms: 10,
       job_window_ms: 200,
       stage_window_ms: 200,
       signal: false}
    )

    {:ok, job} = Oban.insert(@oban, Blocked.new(%{}))
    assert_receive {:executing, id}, 5_000
    assert id == job.id

    :ok = stop_supervised(Lagrange.Platform.Drain)

    refute Lagrange.Platform.Serving.serving?()
    assert [] == @oban |> Oban.check_all_queues() |> Enum.flat_map(& &1.running)
    assert TestRepo.get!(Oban.Job, id).state == "available"
  end

  defmodule Singleton do
    use Oban.Worker, queue: :drain_singleton

    @impl Oban.Worker
    def perform(%Oban.Job{id: id}) do
      running = :ets.update_counter(Lagrange.Platform.DrainTest, :running, 1)
      [{:test, test}] = :ets.lookup(Lagrange.Platform.DrainTest, :test)
      send(test, {:started, id, running, self()})

      receive do
        :finish -> :ets.update_counter(Lagrange.Platform.DrainTest, :running, -1)
      end

      :ok
    end
  end

  @tag subject: "deployment/FR-071/S3"
  test "the incoming release runs a one-at-a-time queue only after the outgoing one releases it" do
    :ets.new(__MODULE__, [:named_table, :public])
    :ets.insert(__MODULE__, [{:running, 0}, {:test, self()}])

    LagrangeTestKit.Config.with_config(:lagrange_kernel, %{
      Lagrange.Platform.Drain => [start_paused: true]
    })

    queue = [
      repo: TestRepo,
      notifier: Oban.Notifiers.PG,
      peer: false,
      plugins: false,
      stage_interval: 50
    ]

    start_supervised!(
      {Oban,
       [name: :outgoing_oban, node: "a", queues: [drain_singleton: 1], testing: :disabled] ++
         queue},
      id: :outgoing_oban
    )

    incoming =
      Lagrange.Platform.Drain.paused(
        name: :incoming_oban,
        node: "b",
        queues: [drain_singleton: 1]
      )

    start_supervised!({Oban, incoming ++ [testing: :disabled] ++ queue}, id: :incoming_oban)

    {:ok, outgoing} =
      Lagrange.Platform.Drain.start_link(
        name: :outgoing_drain,
        oban: :outgoing_oban,
        start_paused: false,
        health_interval_ms: 10,
        job_window_ms: 5_000,
        stage_window_ms: 10,
        signal: false
      )

    start_supervised!(
      {Lagrange.Platform.Drain,
       name: :incoming_drain,
       oban: :incoming_oban,
       siblings: fn -> [:"acme_a@127.0.0.1"] end,
       health_interval_ms: 10,
       job_window_ms: 5_000,
       stage_window_ms: 10,
       signal: false}
    )

    {:ok, _} = Oban.insert(:outgoing_oban, Singleton.new(%{n: 1}))
    {:ok, _} = Oban.insert(:outgoing_oban, Singleton.new(%{n: 2}))

    assert_receive {:started, first, 1, first_pid}, 5_000
    refute_receive {:started, _, _, _}, 300

    Process.unlink(outgoing)
    stopping = Task.async(fn -> GenServer.stop(outgoing, :shutdown, :infinity) end)
    refute_receive {:started, _, _, _}, 300

    send(first_pid, :finish)
    assert_receive {:started, second, 1, second_pid}, 5_000
    assert second != first
    send(second_pid, :finish)
    assert :ok = Task.await(stopping, 10_000)
    :ok = stop_supervised(:incoming_drain)
    :ok = stop_supervised(:incoming_oban)
  end

  defmodule Held do
    use Oban.Worker, queue: :drain_topic

    @impl Oban.Worker
    def perform(%Oban.Job{id: id}) do
      send(Lagrange.Platform.DrainTest, {:held_ran, id})
      :ok
    end
  end

  for topic <- ["axonn:drain", "lagrange:drain"] do
    @tag subject: "platform/FR-274/S2"
    test "a held release runs its queue once a sibling releases on #{topic}" do
      Process.register(self(), __MODULE__)

      start_supervised!(
        {Oban,
         name: :held_oban,
         repo: TestRepo,
         queues: [drain_topic: [limit: 1, paused: true]],
         notifier: Oban.Notifiers.PG,
         peer: false,
         plugins: false,
         stage_interval: 50,
         testing: :disabled},
        id: :held_oban
      )

      start_supervised!(
        {Lagrange.Platform.Drain,
         name: :held_drain,
         oban: :held_oban,
         start_paused: true,
         siblings: fn -> [:"acme_a@127.0.0.1"] end,
         health_interval_ms: 10,
         job_window_ms: 60_000,
         stage_window_ms: 10,
         signal: false}
      )

      {:ok, job} = Oban.insert(:held_oban, Held.new(%{}))
      sibling = spawn(fn -> :ok end)

      Phoenix.PubSub.broadcast(
        Lagrange.Platform.Config.pubsub(),
        unquote(topic),
        {:jobs_released, sibling}
      )

      assert_receive {:held_ran, id}, 5_000
      assert id == job.id
      :ok = stop_supervised(:held_drain)
      :ok = stop_supervised(:held_oban)
    end
  end

  @tag subject: "deployment/FR-2219/S1"
  test "a resumed release runs its queue again after its Oban restarts paused" do
    Process.register(self(), __MODULE__)

    start_supervised!(
      {Oban,
       name: :restarted_oban,
       repo: TestRepo,
       queues: [drain_topic: [limit: 1, paused: true]],
       notifier: Oban.Notifiers.PG,
       peer: false,
       plugins: false,
       stage_interval: 50,
       testing: :disabled},
      id: :restarted_oban
    )

    start_supervised!(
      {Lagrange.Platform.Drain,
       name: :restarted_drain,
       oban: :restarted_oban,
       start_paused: true,
       siblings: fn -> [] end,
       health_interval_ms: 10,
       job_window_ms: 60_000,
       stage_window_ms: 10,
       signal: false}
    )

    {:ok, first} = Oban.insert(:restarted_oban, Held.new(%{n: 1}))
    assert_receive {:held_ran, id}, 5_000
    assert id == first.id

    old = Oban.whereis(:restarted_oban)
    ref = Process.monitor(old)
    Process.exit(old, :kill)
    assert_receive {:DOWN, ^ref, :process, ^old, :killed}

    second = TestRepo.insert!(Held.new(%{n: 2}))
    assert_receive {:held_ran, id}, 5_000
    assert id == second.id
    :ok = stop_supervised(:restarted_drain)
    :ok = stop_supervised(:restarted_oban)
  end
end
