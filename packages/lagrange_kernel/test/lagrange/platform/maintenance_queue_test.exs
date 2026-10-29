defmodule Lagrange.Platform.MaintenanceQueueTest do
  # Sync: shared_sandbox -- the test's Oban producers read the jobs through the test's sandbox connection.
  use ExUnit.Case, async: false

  alias Lagrange.Accounts.ApiIdempotencyKey.AshOban.ActionWorker.Prune
  alias Lagrange.Accounts.Workers.PasskeyChallengeExpiryWorker
  alias Lagrange.Platform.TestRepo

  @oban Lagrange.Platform.MaintenanceQueueTest.Oban

  defmodule Reconcile do
    use Oban.Worker, queue: :hosting_reconcile

    @impl Oban.Worker
    def perform(_job) do
      send(Lagrange.Platform.MaintenanceQueueTest, :reconciling)

      receive do
        :never -> :ok
      end
    end
  end

  setup do
    owner = Ecto.Adapters.SQL.Sandbox.start_owner!(TestRepo, shared: true)
    on_exit(fn -> Ecto.Adapters.SQL.Sandbox.stop_owner(owner) end)
    Process.register(self(), __MODULE__)

    test = self()
    handler = "#{inspect(__MODULE__)}-#{System.unique_integer()}"

    :telemetry.attach(
      handler,
      [:oban, :job, :stop],
      fn _event, _measure, %{conf: %{name: @oban}, job: job, state: state}, _config ->
        send(test, {:stopped, job.worker, job.queue, state})
      end,
      nil
    )

    on_exit(fn -> :telemetry.detach(handler) end)
    :ok
  end

  defp start_oban(queues) do
    start_supervised!(
      {Oban,
       name: @oban,
       repo: TestRepo,
       queues: queues,
       notifier: Oban.Notifiers.PG,
       peer: false,
       plugins: false,
       stage_interval: 50,
       shutdown_grace_period: 10,
       testing: :disabled}
    )
  end

  @tag scenario: "platform/FR-071/S2"
  test "a due passkey challenge expiry starts while a hosting reconcile is executing" do
    start_oban(Lagrange.Platform.Config.jobs()[:queues] ++ [hosting_reconcile: 1])

    {:ok, _} = Oban.insert(@oban, Reconcile.new(%{}))
    assert_receive :reconciling, 5_000

    {:ok, _} = Oban.insert(@oban, PasskeyChallengeExpiryWorker.new(%{}))

    assert_receive {:stopped, "Lagrange.Accounts.Workers.PasskeyChallengeExpiryWorker",
                    "maintenance", :success},
                   5_000

    assert [%{queue: "hosting_reconcile", running: [_reconcile]}] =
             @oban |> Oban.check_all_queues() |> Enum.filter(&(&1.queue == "hosting_reconcile"))
  end

  @tag scenario: "platform/FR-071/S3"
  test "a job stranded on hosting_reconcile neither blocks nor duplicates the next one on maintenance" do
    start_oban(Lagrange.Platform.Config.jobs()[:queues])

    {:ok, stranded} =
      Oban.insert(@oban, PasskeyChallengeExpiryWorker.new(%{}, queue: :hosting_reconcile))

    {:ok, _} = Oban.insert(@oban, PasskeyChallengeExpiryWorker.new(%{}))

    assert_receive {:stopped, "Lagrange.Accounts.Workers.PasskeyChallengeExpiryWorker",
                    "maintenance", :success},
                   5_000

    assert TestRepo.get!(Oban.Job, stranded.id).state == "available"

    {:ok, _} = Oban.insert(Prune.new(%{}, queue: :hosting_reconcile))
    assert {:ok, %Oban.Job{conflict?: false, queue: "maintenance"}} = Oban.insert(Prune.new(%{}))
  end
end
