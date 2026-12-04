defmodule Lagrange.Platform.HeapBoundTest do
  @moduledoc "A growing process is ended alone (`platform/FR-339`)."
  # Sync: node_global -- sets the heap bound of every process the node starts
  use ExUnit.Case, async: false

  import Lagrange.Platform.TestSupport.Eventually

  alias Lagrange.Platform.Bulkhead
  alias Lagrange.Platform.Test.FixtureProduct

  @moduletag capture_log: true

  defmodule Report do
    @moduledoc false
    def log(event, %{config: %{test: test}}) do
      text = event |> :logger_formatter.format(%{}) |> IO.chardata_to_string()
      if text =~ "maximum heap size reached", do: send(test, :heap_bound_logged)
    end
  end

  setup do
    held = :erlang.system_flag(:max_heap_size, 0)
    on_exit(fn -> :erlang.system_flag(:max_heap_size, held) end)
  end

  defp start_with(options) do
    LagrangeTestKit.Config.with_config(:lagrange_kernel, %{Lagrange.Platform => options})
    {:ok, {_flags, _children}} = Lagrange.Platform.init(product: FixtureProduct)
    :erlang.system_info(:max_heap_size)
  end

  defp words(mb), do: div(mb * 1024 * 1024, :erlang.system_info(:wordsize))

  @tag scenario: "platform/FR-339/S4"
  test "a process past the bound is ended and logged, and another takes its place" do
    start_with(max_heap_mb: 32)
    :ok = :logger.add_handler(:heap_bound, Report, %{config: %{test: self()}})
    on_exit(fn -> :logger.remove_handler(:heap_bound) end)

    child = {Agent, fn -> Process.register(self(), :heap_bound_child) && [] end}
    bulkhead = start_supervised!({Bulkhead, extension: __MODULE__, children: [child]})
    grown = Process.whereis(:heap_bound_child)
    ref = Process.monitor(grown)

    Agent.cast(grown, fn _ -> Enum.to_list(1..8_000_000) end)

    assert_receive {:DOWN, ^ref, :process, ^grown, :killed}, 10_000
    assert_receive :heap_bound_logged, 2_000
    assert eventually(fn -> Process.whereis(:heap_bound_child) not in [nil, grown] end)
    assert Process.alive?(bulkhead)
  end

  @tag subject: "platform/FR-339/S4/two-gibibytes-unless-set"
  test "the bound is 2 GiB when the product sets none" do
    assert %{size: size, kill: true, error_logger: true} = start_with([])
    assert size == words(2048)
  end

  @tag subject: "platform/FR-339/S4/zero-turns-it-off"
  test "no bound is set at 0" do
    assert %{size: 0} = start_with(max_heap_mb: 0)
  end

  @tag subject: "platform/FR-339/S4/a-tighter-bound-stays"
  test "a tighter bound the VM was started with stays" do
    :erlang.system_flag(:max_heap_size, %{size: words(1024), kill: true, error_logger: true})
    assert %{size: size} = start_with([])
    assert size == words(1024)
  end
end
