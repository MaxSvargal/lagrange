defmodule Lagrange.Platform.MaintenanceQueueTest do
  # Sync: shared_sandbox -- the test's Oban producers read the jobs through the test's sandbox connection.
  use ExUnit.Case, async: false

  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Lagrange.Accounts.ApiIdempotencyKey.AshOban.ActionWorker.Prune
  alias Lagrange.Accounts.Workers.PasskeyChallengeExpiryWorker
  alias Lagrange.Platform.InvariantReconciler
  alias Lagrange.Platform.TestRepo
  alias Lagrange.Platform.TestSupport.Generators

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

  defmodule Sink do
    @behaviour Lagrange.Resource.Invariants.Sink

    @impl Lagrange.Resource.Invariants.Sink
    def report(issue),
      do: send(Lagrange.Config.fetch_env!(:lagrange_kernel, __MODULE__), {:issue, issue})
  end

  defmodule Grant do
    use Ash.Resource,
      domain: Lagrange.Platform.MaintenanceQueueTest.Grants,
      data_layer: Ash.DataLayer.Ets,
      extensions: [Lagrange.Resource.Invariants]

    multitenancy do
      strategy(:attribute)
      attribute(:tenant_id)
    end

    attributes do
      uuid_primary_key(:id)
      attribute(:tenant_id, :uuid, allow_nil?: false, public?: true)
      attribute(:credits_left, :integer, allow_nil?: false, public?: true)
    end

    actions do
      defaults([:read, create: :*, update: :*])
    end

    invariants do
      invariant(:never_overdrawn,
        holds: expr(credits_left >= 0),
        after: [:update],
        enforce: :report,
        explain: "No credits left."
      )
    end
  end

  defmodule Grants do
    use Ash.Domain, validate_config_inclusion?: false

    resources do
      resource(Grant)
    end
  end

  setup context do
    owner = Ecto.Adapters.SQL.Sandbox.start_owner!(TestRepo, shared: true)
    on_exit(fn -> Ecto.Adapters.SQL.Sandbox.stop_owner(owner) end)
    # `with_config/2` gives the test process its one registered name.
    unless context[:config], do: Process.register(self(), __MODULE__)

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

  @tag scenario: "platform/FR-219/S1"
  @tag subject: "platform/FR-219/S1/the-invariant-reconciliation-runs-on"
  @tag :config
  test "the invariant reconciliation runs on maintenance, one pass per tenant" do
    domains = [Grants | Lagrange.Config.ash_domains()]
    with_config(:lagrange_kernel, [{:ash_domains, domains}, {Sink, self()}])
    with_config(:lagrange_resource, [{Lagrange.Resource.Invariants, sink: Sink}])

    broken =
      for _tenant <- 1..2 do
        tenant = Generators.Tenancy.active_tenant()
        Ash.Seed.seed!(Grant, %{tenant_id: tenant.id, credits_left: 5}, tenant: tenant.id)
        row = %{tenant_id: tenant.id, credits_left: -5}
        {tenant.id, Ash.Seed.seed!(Grant, row, tenant: tenant.id).id}
      end

    assert {_schedule, InvariantReconciler} =
             List.keyfind(Lagrange.Platform.Config.jobs()[:crontab], InvariantReconciler, 1)

    start_oban(
      Keyword.take(Lagrange.Platform.Config.jobs()[:queues], [:maintenance, :tenant_work])
    )

    {:ok, _} = Oban.insert(@oban, InvariantReconciler.new(%{}))

    assert_receive {:stopped, "Lagrange.Platform.InvariantReconciler", "maintenance", :success},
                   5_000

    for {tenant, id} <- broken,
        do: assert_received({:issue, %{tenant: ^tenant, key: ^id, action: nil}})

    refute_received {:issue, _issue}
  end
end
