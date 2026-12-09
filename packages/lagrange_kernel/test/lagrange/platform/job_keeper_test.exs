defmodule Lagrange.Platform.JobKeeperTest do
  @moduledoc """
  `platform/FR-338`: a job this node runs is renewed and left alone, a job
  whose node stopped runs again in ten minutes, and a renewed job that
  finishes is recorded finished.
  """
  # Sync: shared_sandbox -- the test's Oban producer reads the job through the test's sandbox connection.
  use ExUnit.Case, async: false

  import Ecto.Query

  alias Lagrange.Platform.JobKeeper
  alias Lagrange.Platform.TestRepo

  defmodule Blocked do
    use Oban.Worker, queue: :keeper_probe, max_attempts: 1

    @impl Oban.Worker
    def perform(%Oban.Job{id: id}) do
      send(Lagrange.Platform.JobKeeperTest, {:executing, id})

      receive do
        :never -> :ok
      end
    end
  end

  defmodule Finishing do
    use Oban.Worker, queue: :keeper_probe, max_attempts: 1

    @impl Oban.Worker
    def perform(%Oban.Job{id: id}) do
      send(Lagrange.Platform.JobKeeperTest, {:executing, id, self()})

      receive do
        :finish -> :ok
      end
    end
  end

  @oban Lagrange.Platform.JobKeeperTest.Oban

  setup do
    owner = Ecto.Adapters.SQL.Sandbox.start_owner!(TestRepo, shared: true)
    on_exit(fn -> Ecto.Adapters.SQL.Sandbox.stop_owner(owner) end)
    Process.register(self(), __MODULE__)

    start_supervised!(
      {Oban,
       name: @oban,
       repo: TestRepo,
       engine: Lagrange.Tenancy.FairEngine,
       queues: [keeper_probe: 2],
       notifier: Oban.Notifiers.PG,
       peer: false,
       plugins: false,
       stage_interval: 50,
       shutdown_grace_period: 100,
       testing: :disabled}
    )

    {:ok, job} = Oban.insert(@oban, Blocked.new(%{}))
    id = job.id
    assert_receive {:executing, ^id}, 5_000
    age(id, 15)
    %{id: id}
  end

  defp age(id, minutes) do
    at = DateTime.add(DateTime.utc_now(), -minutes, :minute)
    TestRepo.update_all(from(j in Oban.Job, where: j.id == ^id), set: [attempted_at: at])
  end

  defp keeper(opts) do
    start_supervised!(
      {JobKeeper, [oban: @oban, name: :keeper, interval_ms: :timer.hours(1)] ++ opts}
    )
  end

  defp rescue_after do
    {Oban.Plugins.Lifeline, opts} =
      TestRepo
      |> Lagrange.Platform.oban_config()
      |> Keyword.fetch!(:plugins)
      |> List.keyfind(Oban.Plugins.Lifeline, 0)

    opts[:rescue_after]
  end

  defp rescue_jobs,
    do: Oban.Engine.rescue_jobs(Oban.config(@oban), Oban.Job, rescue_after: rescue_after())

  defp state(id), do: TestRepo.get!(Oban.Job, id).state

  @tag scenario: "platform/FR-338/S1"
  test "a job the node runs is not rescued and its attempt is not spent", %{id: id} do
    server = keeper([])
    :ok = JobKeeper.tick_now(server)
    {:ok, []} = rescue_jobs()

    assert state(id) == "executing"
  end

  @tag scenario: "platform/FR-338/S2"
  test "a job renewed for its bound is renewed no more", %{id: id} do
    server = keeper(bound_ms: 0)
    :ok = JobKeeper.tick_now(server)
    {:ok, [rescued]} = rescue_jobs()

    assert rescued.id == id
    refute state(id) == "executing"
  end

  @tag scenario: "platform/FR-338/S3"
  test "a job with no renewal for eleven minutes runs again" do
    {:ok, job} =
      TestRepo.insert(%Oban.Job{
        worker: "Elsewhere",
        queue: "keeper_elsewhere",
        args: %{},
        state: "executing",
        attempt: 1,
        max_attempts: 5
      })

    age(job.id, 11)
    {:ok, _rescued} = rescue_jobs()

    assert rescue_after() == :timer.minutes(10)
    assert state(job.id) == "available"
  end

  @tag scenario: "platform/FR-338/S4"
  test "a renewed job that finishes is recorded completed" do
    server = keeper([])
    {:ok, job} = Oban.insert(@oban, Finishing.new(%{}))
    id = job.id
    assert_receive {:executing, ^id, worker}, 5_000
    :ok = JobKeeper.tick_now(server)
    assert TestRepo.get!(Oban.Job, id).meta["renewed_at"]

    ref = Process.monitor(worker)
    send(worker, :finish)
    assert_receive {:DOWN, ^ref, :process, ^worker, _}, 5_000

    assert state(id) == "completed"
  end
end
