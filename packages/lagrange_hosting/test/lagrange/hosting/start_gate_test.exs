defmodule Lagrange.Hosting.StartGateTest do
  @moduledoc "Starts over the node's bound wait their turn, visitors first (`sandbox/FR-313`)."
  use ExUnit.Case, async: false

  import ExUnit.CaptureLog

  alias Lagrange.Hosting.StartGate

  @queued [:lagrange, :hosting, :start_gate, :queued]

  setup do
    Logger.put_module_level(StartGate, :info)
    on_exit(fn -> Logger.delete_module_level(StartGate) end)
    :telemetry_test.attach_event_handlers(self(), [@queued])
    :ok
  end

  @tag scenario: "sandbox/FR-313/S1"
  test "a start over the bound waits for a slot and then runs" do
    start_supervised!({StartGate, limit: 1})
    holder = hold(1, :sandbox)

    waiter = Task.async(fn -> StartGate.run(1, :sandbox, fn -> :started end) end)
    await_waiting(1)
    refute Task.yield(waiter, 0)

    release(holder)
    assert Task.await(waiter) == :started
  end

  @tag scenario: "sandbox/FR-313/S2"
  test "a visitor's start runs before a boot recovery's, and an application start before a sandbox start" do
    start_supervised!({StartGate, limit: 1})
    holder = hold(1, :sandbox)
    test = self()

    waiters =
      for {{priority, kind}, count} <-
            Enum.with_index([{3, :sandbox}, {1, :sandbox}, {1, :application}], 1) do
        waiter =
          Task.async(fn ->
            StartGate.run(priority, kind, fn -> send(test, {:ran, priority, kind}) end)
          end)

        await_waiting(count)
        waiter
      end

    release(holder)
    Enum.each(waiters, &Task.await/1)

    assert ran() == [{1, :application}, {1, :sandbox}, {3, :sandbox}]
  end

  @tag scenario: "sandbox/FR-313/S3"
  test "a start still waiting snoozes, and the queueing is emitted and logged" do
    start_supervised!({StartGate, limit: 1, wait_ms: 50})
    hold(1, :sandbox)

    log =
      capture_log([level: :info], fn ->
        assert {:snooze, _seconds} = StartGate.run(3, :sandbox, fn -> flunk("ran") end)
      end)

    assert_received {@queued, _ref, %{starting: 1, waiting: 1}, %{priority: 3, reason: :slots}}
    assert log =~ "start gate: sandbox start at priority 3 queued, 1/1 starting, 1 waiting"
  end

  @tag scenario: "sandbox/FR-313/S4"
  test "a start snoozes while available memory is under the floor" do
    start_supervised!({StartGate, limit: 3, memory_floor_mb: 2_048, available_mb: fn -> 512 end})

    log =
      capture_log([level: :info], fn ->
        assert {:snooze, _seconds} = StartGate.run(1, :sandbox, fn -> flunk("ran") end)
      end)

    assert_received {@queued, _ref, %{starting: 0}, %{reason: :memory}}
    assert log =~ "512 MB available under the 2048 MB floor"
  end

  test "a holder that exits frees its slot" do
    start_supervised!({StartGate, limit: 1})
    holder = hold(1, :sandbox)
    Process.exit(holder, :kill)

    assert StartGate.run(1, :sandbox, fn -> :started end) == :started
  end

  defp hold(priority, kind) do
    test = self()

    holder =
      spawn(fn ->
        StartGate.run(priority, kind, fn ->
          send(test, :holding)
          receive do: (:release -> :ok)
        end)
      end)

    assert_receive :holding
    holder
  end

  defp release(holder), do: send(holder, :release)

  defp await_waiting(count), do: assert_receive({@queued, _ref, %{waiting: ^count}, _meta})

  defp ran do
    receive do
      {:ran, priority, kind} -> [{priority, kind} | ran()]
    after
      0 -> []
    end
  end
end
