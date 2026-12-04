defmodule Lagrange.Engine.PlatformEntryTest do
  @moduledoc "A product starts the platform with one child (`platform/FR-086`)."
  # Sync: node_global -- stops the platform this suite runs on and starts it under a product's supervisor
  use ExUnit.Case, async: false

  alias Ecto.Adapters.SQL.Sandbox
  alias Lagrange.Platform.Bulkhead
  alias Lagrange.Platform.Test.FixtureProduct
  alias Lagrange.Platform.TestRepo

  @moduletag capture_log: true

  @finished_tasks [:repo_pool_check, :resume_interrupted_steps, :waiting_jobs_check]

  defmodule TableOwner do
    @moduledoc false
    use GenServer

    def start_link(_opts), do: GenServer.start_link(__MODULE__, nil, name: __MODULE__)

    @impl GenServer
    def init(nil) do
      Process.flag(:trap_exit, true)
      {:ok, :ets.new(__MODULE__, [:named_table, :public])}
    end
  end

  defmodule Endpoint do
    @moduledoc false
    use Agent

    def start_link(_opts),
      do: Agent.start_link(fn -> Process.whereis(TestRepo) end, name: __MODULE__)
  end

  setup do
    :ok = Supervisor.terminate_child(Lagrange.Platform.Suite, Lagrange.Platform)

    on_exit(fn ->
      {:ok, _platform} = Supervisor.restart_child(Lagrange.Platform.Suite, Lagrange.Platform)
      Sandbox.mode(TestRepo, :manual)
    end)
  end

  defp scheduled(opts) do
    {:ok, {_flags, children}} = Lagrange.Platform.init([product: FixtureProduct] ++ opts)
    %{start: {Oban, :start_link, [config]}} = Enum.find(children, &(&1.id == Oban))

    for {Oban.Plugins.Cron, cron} <- config[:plugins],
        {_schedule, worker, _options} <- cron[:crontab],
        do: worker
  end

  describe "platform/FR-086/S1" do
    @describetag scenario: "platform/FR-086/S1"

    @tag subject: "platform/FR-086/S1/domains-option-holds-the-schedule"
    test "a product naming its domains schedules only their triggers" do
      assert Lagrange.Engine.Run.AshOban.Scheduler.Abandoned in scheduled([])
      assert scheduled(domains: []) == []
    end

    @tag subject: "platform/FR-086/S1/one-child-starts-the-platform"
    test "the one child starts every part, and a table ahead of it outlives the job queue" do
      product =
        start_supervised!(
          %{
            id: :product,
            type: :supervisor,
            start:
              {Supervisor, :start_link,
               [
                 [TableOwner, {Lagrange.Platform, product: FixtureProduct}, Endpoint],
                 [strategy: :one_for_one]
               ]}
          },
          restart: :temporary
        )

      children = started(Lagrange.Platform)
      ids = Enum.map(children, &elem(&1, 0)) -- @finished_tasks

      assert Enum.take(ids, 4) ==
               [TestRepo, Phoenix.PubSub.Supervisor, Lagrange.TaskSupervisor, Oban]

      assert Enum.take(ids, -2) == [Lagrange.Platform.Drain, AshAuthentication.Supervisor]

      assert ids ==
               TestRepo
               |> Lagrange.Platform.tree(Lagrange.Config.ash_domains(),
                 oban:
                   Lagrange.Platform.oban_config(TestRepo,
                     testing: :manual,
                     queues: [commands: 1]
                   )
               )
               |> Enum.flat_map(&Bulkhead.children/1)
               |> Enum.map(&Supervisor.child_spec(&1, []).id)
               |> Kernel.--(@finished_tasks)

      assert Agent.get(Endpoint, & &1) == Process.whereis(TestRepo)

      {Oban, oban, _kind, _modules} = List.keyfind(children, Oban, 0)

      {Lagrange.Platform.Drain, drain, _kind, _modules} =
        List.keyfind(children, Lagrange.Platform.Drain, 0)

      repo = Process.whereis(TestRepo)
      owner = Process.whereis(TableOwner)

      order =
        for pid <- [drain, oban, repo, owner], into: %{} do
          {Process.monitor(pid), pid}
        end

      :ok = stop_supervised(:product)
      refute Process.alive?(product)

      assert downs(order) == [drain, oban, repo, owner]
    end
  end

  defp started(supervisor) do
    supervisor
    |> Supervisor.which_children()
    |> Enum.reverse()
    |> Enum.flat_map(&unbulkheaded/1)
  end

  defp unbulkheaded({{Bulkhead, _extension}, bulkhead, _kind, _modules}) do
    [{_name, supervisor, :supervisor, _modules}] = Supervisor.which_children(bulkhead)
    started(supervisor)
  end

  defp unbulkheaded(child), do: [child]

  defp downs(refs) when map_size(refs) == 0, do: []

  defp downs(refs) do
    receive do
      {:DOWN, ref, :process, pid, _reason} when is_map_key(refs, ref) ->
        [pid | downs(Map.delete(refs, ref))]
    after
      10_000 -> flunk("still running: #{inspect(Map.values(refs))}")
    end
  end
end
