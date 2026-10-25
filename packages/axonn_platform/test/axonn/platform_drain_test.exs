defmodule Axonn.Platform.DrainTest do
  @moduledoc """
  A job still executing when the drain window ends is handed back to
  `available` and no longer runs here (`deployment/FR-071/S4`).
  """
  # Sync: shared_sandbox -- the test's Oban producer reads the job through the test's sandbox connection.
  use ExUnit.Case, async: false

  alias Axonn.Platform.TestRepo

  defmodule Blocked do
    use Oban.Worker, queue: :drain_probe

    @impl Oban.Worker
    def perform(%Oban.Job{id: id}) do
      send(Axonn.Platform.DrainTest, {:executing, id})

      receive do
        :never -> :ok
      end
    end
  end

  @oban Axonn.Platform.DrainTest.Oban

  setup do
    :ok = Ecto.Adapters.SQL.Sandbox.checkout(TestRepo)
    Ecto.Adapters.SQL.Sandbox.mode(TestRepo, {:shared, self()})
    Process.register(self(), __MODULE__)
    on_exit(&Axonn.Platform.Serving.reset/0)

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
    start_supervised!(
      {Axonn.Platform.Drain,
       oban: @oban, health_interval_ms: 10, job_window_ms: 200, stage_window_ms: 200, signal: false}
    )

    {:ok, job} = Oban.insert(@oban, Blocked.new(%{}))
    assert_receive {:executing, id}, 5_000
    assert id == job.id

    :ok = stop_supervised(Axonn.Platform.Drain)

    refute Axonn.Platform.Serving.serving?()
    assert [] == @oban |> Oban.check_all_queues() |> Enum.flat_map(& &1.running)
    assert TestRepo.get!(Oban.Job, id).state == "available"
  end
end
