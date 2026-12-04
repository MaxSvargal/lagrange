defmodule Lagrange.Platform.BulkheadTest do
  @moduledoc "An extension fails apart from the platform and the others (`platform/FR-339`)."
  # Sync: node_global -- stops and starts the platform this suite runs on
  use ExUnit.Case, async: false

  import ExUnit.CaptureLog
  import Lagrange.Platform.TestSupport.Eventually

  alias Ecto.Adapters.SQL.Sandbox
  alias Lagrange.Platform.Bulkhead
  alias Lagrange.Platform.Test.FixtureProduct
  alias Lagrange.Platform.TestRepo

  @moduletag capture_log: true

  defmodule Child do
    @moduledoc false
    use GenServer

    def child_spec(name),
      do: %{id: name, start: {__MODULE__, :start_link, [name]}}

    def start_link(name), do: GenServer.start_link(__MODULE__, name, name: name)

    def behave(name, how), do: :persistent_term.put({__MODULE__, name}, how)

    @impl true
    def init(name) do
      Process.flag(:trap_exit, true)

      case :persistent_term.get({__MODULE__, name}, :well) do
        :well -> {:ok, name}
        {:crashing, starts} -> crash(name, starts)
        {:refusing, starts} -> refuse(starts)
      end
    end

    defp crash(name, starts) do
      :counters.add(starts, 1, 1)
      if :counters.get(starts, 1) > 3, do: {:ok, name}, else: {:ok, name, {:continue, :crash}}
    end

    defp refuse(starts) do
      :counters.add(starts, 1, 1)
      {:stop, :refused}
    end

    @impl true
    def handle_continue(:crash, name), do: {:stop, :crashed, name}
  end

  defmodule Faulty do
    @moduledoc false
    @behaviour Lagrange.Extension

    @impl Lagrange.Extension
    def children(_options), do: [{Child, :faulty}]
  end

  defmodule Steady do
    @moduledoc false
    @behaviour Lagrange.Extension

    @impl Lagrange.Extension
    def children(_options), do: [{Child, :steady}]
  end

  defmodule Childless do
    @moduledoc false
    @behaviour Lagrange.Extension

    @impl Lagrange.Extension
    def children(_options), do: [{:capability, :not_held_by_the_fixture, {Child, :unheld}}]
  end

  setup do
    on_exit(fn -> :persistent_term.erase({Child, :faulty}) end)
  end

  defp restart_platform do
    _stopped = Supervisor.terminate_child(Lagrange.Platform.Suite, Lagrange.Platform)
    Supervisor.restart_child(Lagrange.Platform.Suite, Lagrange.Platform)
  end

  defp platform_with(extensions) do
    LagrangeTestKit.Config.with_config(:lagrange_kernel,
      lagrange_extensions: [always: extensions]
    )

    on_exit(fn ->
      {:ok, _platform} = restart_platform()
      Sandbox.mode(TestRepo, :manual)
    end)
  end

  defp parent(name) do
    {:parent, pid} = name |> Process.whereis() |> Process.info(:parent)
    pid
  end

  # The kill and three starts that crash are one exit more than a supervisor allows.
  defp crash(name) do
    ref = Process.monitor(parent(name))
    Child.behave(name, {:crashing, :counters.new(1, [])})
    Process.exit(Process.whereis(name), :kill)
    assert_receive {:DOWN, ^ref, :process, _supervisor, _reason}, 5_000
  end

  defp bulkhead(opts) do
    defaults = [
      extension: Faulty,
      children: [{Child, :faulty}],
      first_delay_ms: 10,
      longest_delay_ms: 40
    ]

    start_supervised!({Bulkhead, Keyword.merge(defaults, opts)})
  end

  describe "platform/FR-339/S1" do
    @tag scenario: "platform/FR-339/S1"
    test "a crash loop leaves the platform, the repo and another extension running" do
      platform_with([Faulty, Steady])
      {:ok, _platform} = restart_platform()

      running = [
        Lagrange.Platform,
        TestRepo,
        Lagrange.TaskSupervisor,
        :steady,
        Lagrange.Platform.Drain
      ]

      before = Enum.map(running, &Process.whereis/1)
      assert Enum.all?(before, &is_pid/1)

      crash(:faulty)

      assert eventually(fn -> Process.whereis(:faulty) end, budget_ms: 10_000)
      assert Enum.map(running, &Process.whereis/1) == before
    end

    @tag subject: "platform/FR-339/S1/no-children-no-supervisor"
    test "an extension whose children the product does not hold has no supervisor" do
      LagrangeTestKit.Config.with_config(:lagrange_kernel,
        lagrange_extensions: [always: [Childless, Steady]]
      )

      oban = Lagrange.Platform.oban_config(TestRepo, queues: [commands: 1])
      tree = Lagrange.Platform.tree(TestRepo, [], oban: oban)
      extensions = for {Bulkhead, opts} <- tree, do: opts[:extension]

      assert Steady in extensions
      refute Childless in extensions
      assert {Child, :steady} in Enum.flat_map(tree, &Bulkhead.children/1)
    end
  end

  describe "platform/FR-339/S2" do
    @tag scenario: "platform/FR-339/S2"
    test "the children of a supervisor that gave up run again, and the log names the extension" do
      bulkhead = bulkhead([])

      log =
        capture_log(fn ->
          crash(:faulty)
          assert eventually(fn -> Process.whereis(:faulty) end)
        end)

      assert Process.alive?(bulkhead)
      assert log =~ "the children of #{inspect(Faulty)} are down, and start again in 10 ms"
    end

    @tag subject: "platform/FR-339/S2/the-delay-grows-to-its-longest"
    test "the delay doubles up to the longest while a start fails" do
      bulkhead([])

      log =
        capture_log(fn ->
          ref = Process.monitor(parent(:faulty))
          starts = :counters.new(1, [])
          Child.behave(:faulty, {:refusing, starts})
          Process.exit(Process.whereis(:faulty), :kill)
          assert_receive {:DOWN, ^ref, :process, _supervisor, _reason}, 5_000
          given_up = :counters.get(starts, 1)
          assert eventually(fn -> :counters.get(starts, 1) >= given_up + 5 end)
          Child.behave(:faulty, :well)
          assert eventually(fn -> Process.whereis(:faulty) end)
        end)

      assert [10, 20, 40 | _] = delays(log)
      assert Enum.max(delays(log)) == 40
    end

    @tag subject: "platform/FR-339/S2/a-steady-run-resets-the-delay"
    test "a supervisor that ran for the steady time starts again at the first delay" do
      bulkhead(steady_ms: 0)

      log =
        capture_log(fn ->
          for _ <- 1..3 do
            crash(:faulty)
            assert eventually(fn -> Process.whereis(:faulty) end)
          end
        end)

      assert log |> delays() |> Enum.uniq() == [10]
    end
  end

  describe "platform/FR-339/S3" do
    @tag scenario: "platform/FR-339/S3"
    test "a child refusing at boot fails the platform's start, naming its extension" do
      platform_with([Steady, Faulty])
      Process.flag(:trap_exit, true)
      :ok = Supervisor.terminate_child(Lagrange.Platform.Suite, Lagrange.Platform)
      Child.behave(:faulty, {:refusing, :counters.new(1, [])})

      assert {:error, {:shutdown, {:failed_to_start_child, {Bulkhead, Faulty}, reason}}} =
               Lagrange.Platform.start_link(product: FixtureProduct)

      assert {:shutdown, {:failed_to_start_child, :faulty, :refused}} = reason
      refute Process.whereis(:steady)
    end
  end

  @tag subject: "Lagrange.Platform.Bulkhead/stops-its-children-in-order"
  test "stopping it stops its children, the last first" do
    bulkhead(children: [{Child, :first}, {Child, :second}])
    second = Process.monitor(:second)
    first = Process.monitor(:first)

    :ok = stop_supervised({Bulkhead, Faulty})

    assert [down(), down()] == [second, first]
  end

  @tag subject: "Lagrange.Platform.Bulkhead/a-walker-finds-the-supervisor"
  test "a walker of the tree finds the supervisor and any other call is refused" do
    bulkhead = bulkhead([])
    parent = parent(:faulty)

    assert [{_name, ^parent, :supervisor, [Supervisor]}] = Supervisor.which_children(bulkhead)
    assert GenServer.call(bulkhead, :anything) == {:error, :badcall}
    assert Process.alive?(bulkhead)
  end

  defp down do
    receive do
      {:DOWN, ref, :process, _child, :shutdown} -> ref
    after
      5_000 -> flunk("a child is still running")
    end
  end

  defp delays(log) do
    for [_line, ms] <- Regex.scan(~r/start again in (\d+) ms/, log), do: String.to_integer(ms)
  end
end
