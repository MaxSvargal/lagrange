defmodule Lagrange.Hosting.StartGateTest do
  @moduledoc "Starts over the node's bound wait their turn, visitors first (`sandbox/FR-313`)."
  use ExUnit.Case, async: false

  import ExUnit.CaptureLog

  alias Lagrange.Hosting.StartGate

  @queued [:lagrange, :hosting, :start_gate, :queued]
  @floor_passed [:lagrange, :hosting, :start_gate, :floor_passed]

  setup do
    Logger.put_module_level(StartGate, :info)
    on_exit(fn -> Logger.delete_module_level(StartGate) end)
    :telemetry_test.attach_event_handlers(self(), [@queued, @floor_passed])
    :ok
  end

  @tag scenario: "sandbox/FR-313/S1"
  test "a start over the bound waits for a slot and then runs" do
    start_supervised!({StartGate, limit: 1})
    holder = hold(job(1))

    waiter = Task.async(fn -> StartGate.run(job(1), :sandbox, fn -> :started end) end)
    await_waiting(1)
    refute Task.yield(waiter, 0)

    release(holder)
    assert Task.await(waiter) == :started
  end

  @tag scenario: "sandbox/FR-313/S2"
  test "a visitor's start runs before a boot recovery's, and an application start before a sandbox start" do
    start_supervised!({StartGate, limit: 1})
    holder = hold(job(1))

    waiters =
      for {{priority, kind}, count} <-
            Enum.with_index([{3, :sandbox}, {1, :sandbox}, {1, :application}], 1) do
        waiter = recording(job(priority), kind)
        await_waiting(count)
        waiter
      end

    release(holder)
    Enum.each(waiters, &Task.await/1)

    assert ran() == [{1, :application}, {1, :sandbox}, {3, :sandbox}]
  end

  @tag scenario: "sandbox/FR-313/S2"
  test "a boot recovery's start queued minutes ago runs before a visitor's queued now" do
    start_supervised!({StartGate, limit: 1})
    holder = hold(job(1))

    recovery = recording(job(3, ago_s: 180), :sandbox)
    await_waiting(1)
    visitor = recording(job(1), :sandbox)
    await_waiting(2)

    release(holder)
    Enum.each([recovery, visitor], &Task.await/1)

    assert ran() == [{3, :sandbox}, {1, :sandbox}]
  end

  @tag scenario: "sandbox/FR-313/S3"
  test "a start still waiting snoozes, and the queueing is emitted and logged" do
    start_supervised!({StartGate, limit: 1, wait_ms: 50})
    hold(job(1))

    log =
      capture_log([level: :info], fn ->
        assert {:snooze, _seconds} = StartGate.run(job(3), :sandbox, fn -> flunk("ran") end)
      end)

    assert_received {@queued, _ref, %{starting: 1, waiting: 1}, %{priority: 3, reason: :slots}}
    assert log =~ "start gate: sandbox start at priority 3 queued, 1/1 starting, 1 waiting"
  end

  @tag scenario: "sandbox/FR-313/S3"
  test "a slot freed while memory was short goes to a waiter once memory returns" do
    test = self()
    memory = :counters.new(1, [])
    :counters.put(memory, 1, 4_096)

    available_mb = fn ->
      send(test, :memory_read)
      :counters.get(memory, 1)
    end

    start_supervised!(
      {StartGate, limit: 1, wait_ms: 100, memory_floor_mb: 2_048, available_mb: available_mb}
    )

    holder = hold(job(1))
    waiter = Task.async(fn -> StartGate.run(job(1), :sandbox, fn -> :started end) end)
    await_waiting(1)
    flush(:memory_read)

    :counters.put(memory, 1, 512)
    release(holder)
    assert_receive :memory_read
    :counters.put(memory, 1, 4_096)

    assert Task.await(waiter) == :started
  end

  @tag scenario: "sandbox/FR-313/S4"
  test "a start snoozes while available memory is under the floor" do
    start_supervised!({StartGate, limit: 3, memory_floor_mb: 2_048, available_mb: fn -> 512 end})

    log =
      capture_log([level: :info], fn ->
        assert {:snooze, _seconds} = StartGate.run(job(1), :sandbox, fn -> flunk("ran") end)
      end)

    assert_received {@queued, _ref, %{starting: 0}, %{reason: :memory}}
    assert log =~ "512 MB available under the 2048 MB floor"
  end

  @tag scenario: "sandbox/FR-313/S4"
  test "a start queued 5 minutes ago starts through the memory floor" do
    start_supervised!({StartGate, limit: 3, memory_floor_mb: 2_048, available_mb: fn -> 512 end})

    log =
      capture_log(fn ->
        assert StartGate.run(job(1, ago_s: 301), :sandbox, fn -> :started end) == :started
      end)

    assert_received {@floor_passed, _ref, %{available_mb: 512}, %{priority: 1, kind: :sandbox}}
    assert log =~ "starts after 301 s queued, 512 MB available under the 2048 MB floor"
  end

  test "a start inside a held one, in a process it spawned, runs in that slot" do
    start_supervised!({StartGate, limit: 1})

    assert StartGate.run(job(1), :sandbox, fn ->
             Task.await(
               Task.async(fn -> StartGate.run(job(1), :application, fn -> :nested end) end)
             )
           end) == :nested
  end

  test "a holder that exits frees its slot" do
    start_supervised!({StartGate, limit: 1})
    holder = hold(job(1))
    Process.exit(holder, :kill)

    assert StartGate.run(job(1), :sandbox, fn -> :started end) == :started
  end

  defp job(priority, opts \\ []) do
    %Oban.Job{
      priority: priority,
      inserted_at: DateTime.add(DateTime.utc_now(), -Keyword.get(opts, :ago_s, 0))
    }
  end

  defp hold(job) do
    test = self()

    holder =
      spawn(fn ->
        StartGate.run(job, :sandbox, fn ->
          send(test, :holding)
          receive do: (:release -> :ok)
        end)
      end)

    on_exit(fn -> Process.exit(holder, :kill) end)
    assert_receive :holding
    holder
  end

  defp recording(job, kind) do
    test = self()

    Task.async(fn ->
      StartGate.run(job, kind, fn -> send(test, {:ran, job.priority, kind}) end)
    end)
  end

  defp release(holder), do: send(holder, :release)

  defp await_waiting(count), do: assert_receive({@queued, _ref, %{waiting: ^count}, _meta})

  defp flush(message) do
    receive do
      ^message -> flush(message)
    after
      0 -> :ok
    end
  end

  defp ran do
    receive do
      {:ran, priority, kind} -> [{priority, kind} | ran()]
    after
      0 -> []
    end
  end
end
