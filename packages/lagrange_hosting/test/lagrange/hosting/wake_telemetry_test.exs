defmodule Lagrange.Hosting.WakeTelemetryTest do
  @moduledoc """
  A wake emits its duration from the cold start a request queued to the
  application's first answer, with its environment and cause, and records it
  (`sandbox/FR-333`).
  """
  use Lagrange.Platform.DataCase, async: true

  require Ash.Query

  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Lagrange.Hosting.ApplicationLiveness
  alias Lagrange.Hosting.OperationRecord
  alias Lagrange.Hosting.SandboxRecord
  alias Lagrange.Hosting.Test.Generators
  alias Lagrange.Hosting.Test.Mechanism
  alias Lagrange.Hosting.Wakes
  alias Lagrange.Hosting.Workers.StartApplication

  @stack :wake_telemetry
  @event [:lagrange, :hosting, :wake, :ready]

  setup do
    Mechanism.install(:healthy, stack: @stack)
    with_config(:lagrange_hosting, [{ApplicationLiveness, hold_ms: 0, poll_ms: 0}])
    environment = Generators.environment(target_stack: @stack)
    ref = :telemetry_test.attach_event_handlers(self(), [@event])
    on_exit(fn -> :telemetry.detach(ref) end)
    {:ok, record: running(environment)}
  end

  @tag scenario: "sandbox/FR-333/S1"
  test "the application's first answer emits one wake with its duration and cause", ctx do
    answer_on_second_probe(ctx.record)
    queued = DateTime.add(DateTime.utc_now(), -3_000, :millisecond)

    assert :ok = perform(ctx.record, wake(queued))

    assert_received {@event, _ref, %{duration_ms: ms}, metadata}
    assert ms >= 3_000
    assert metadata.environment_id == ctx.record.environment_ref
    assert metadata.cause == :visitor
    assert metadata.waited == :none
    refute_received {@event, _ref, _measurements, _metadata}

    assert [%{duration_ms: ^ms}] = wake_records(ctx.record)
    assert %{count: 1, p50_ms: ^ms} = Wakes.summary()
  end

  @tag scenario: "sandbox/FR-333/S1"
  test "a running sandbox whose application never answers emits no wake", ctx do
    Mechanism.on_execute(fn
      {"sh", ["-c", script]} -> if script =~ "pgrep", do: %{stdout: "leave-it 3600\n"}
      _other -> nil
    end)

    perform(ctx.record, wake(DateTime.utc_now()))

    refute_received {@event, _ref, _measurements, _metadata}
    assert wake_records(ctx.record) == []
  end

  defp wake(queued) do
    Wakes.from_job(%Oban.Job{args: %{"visitor" => true}, inserted_at: queued, attempt: 1})
  end

  defp perform(record, wake) do
    StartApplication.perform(%Oban.Job{
      args: %{"sandbox_id" => record.id, "wake" => wake},
      attempt: 1,
      max_attempts: 1
    })
  end

  defp wake_records(record) do
    OperationRecord
    |> Ash.Query.filter(sandbox_ref == ^record.id and failure_detail == "wake:visitor")
    |> Ash.read!(authorize?: false)
  end

  defp answer_on_second_probe(record) do
    [_host, port] = String.split(record.address, ":")
    probes = :counters.new(1, [])

    Mechanism.on_execute(fn
      {"sh", ["-c", script]} ->
        if script =~ "pgrep" do
          :counters.add(probes, 1, 1)
          if :counters.get(probes, 1) == 2, do: listen(String.to_integer(port))
          %{stdout: "start-it\n"}
        end

      _other ->
        nil
    end)
  end

  defp listen(port) do
    {:ok, _socket} = :gen_tcp.listen(port, ip: {127, 0, 0, 1}, reuseaddr: true)
  end

  defp running(environment) do
    record =
      Ash.create!(
        SandboxRecord,
        %{
          id: Ash.UUID.generate(),
          owner_ref: "owner-#{System.unique_integer([:positive])}",
          environment_ref: environment.id,
          mechanism: @stack
        },
        action: :provision,
        authorize?: false
      )

    Mechanism.set_status(record, :running)
    Ash.update!(record, %{address: closed_address()}, action: :mark_running, authorize?: false)
  end

  defp closed_address do
    {:ok, socket} = :gen_tcp.listen(0, ip: {127, 0, 0, 1})
    {:ok, port} = :inet.port(socket)
    :gen_tcp.close(socket)
    "127.0.0.1:#{port}"
  end
end
