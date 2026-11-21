defmodule Lagrange.RenamedWorkersTest do
  @moduledoc "A queued job of a renamed worker runs as the current module (`platform/FR-230`)."
  # Sync: shared_sandbox -- the test's Oban producers read the jobs through the test's sandbox connection.
  use ExUnit.Case, async: false

  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Lagrange.Platform.TestRepo

  @oban Lagrange.RenamedWorkersTest.Oban
  @former "Lagrange.RenamedWorkersTest.FormerWorker"

  defmodule Current do
    use Oban.Worker, queue: :renamed

    @impl Oban.Worker
    def perform(_job), do: :ok
  end

  defmodule Renames do
    @behaviour Lagrange.Extension

    @impl Lagrange.Extension
    def renamed_workers, do: %{"Lagrange.RenamedWorkersTest.FormerWorker" => Current}
  end

  defmodule Renamed do
    use Lagrange.Product

    identity do
      name("Renamed")
      currency(:usd)
    end

    extensions do
      extension(Lagrange.RenamedWorkersTest.Renames)
    end
  end

  setup do
    owner = Ecto.Adapters.SQL.Sandbox.start_owner!(TestRepo, shared: true)
    on_exit(fn -> Ecto.Adapters.SQL.Sandbox.stop_owner(owner) end)

    test = self()
    handler = "#{inspect(__MODULE__)}-#{System.unique_integer()}"

    :telemetry.attach(
      handler,
      [:oban, :job, :stop],
      fn _event, _measure, %{conf: %{name: @oban}, job: job, state: state}, _config ->
        send(test, {:stopped, job.worker, state})
      end,
      nil
    )

    on_exit(fn -> :telemetry.detach(handler) end)
    :ok
  end

  @tag scenario: "platform/FR-230/S1"
  @tag subject: "platform/FR-230/S1/a-queued-job-of-a-renamed-worker-runs"
  test "boot points an available job at the current module and the queue completes it" do
    with_config(:lagrange_kernel, product: Renamed)

    TestRepo.insert!(Oban.Job.new(%{}, worker: @former, queue: "renamed"))

    assert :ok = Lagrange.Platform.Kernel.boot()

    start_supervised!(
      {Oban,
       name: @oban,
       repo: TestRepo,
       queues: [renamed: 1],
       notifier: Oban.Notifiers.PG,
       peer: false,
       plugins: false,
       stage_interval: 50,
       shutdown_grace_period: 10,
       testing: :disabled}
    )

    assert_receive {:stopped, worker, :success}, 5_000
    assert worker == inspect(Current)
  end
end
