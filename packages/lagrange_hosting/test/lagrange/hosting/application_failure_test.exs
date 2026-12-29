defmodule Lagrange.Hosting.ApplicationFailureTest do
  @moduledoc """
  `sandbox/FR-304`: an application that exits after its start, or never
  answers, settles its sandbox `failed` for the tenant's reasons with the
  end of its log, and the gateway reports a fault instead of a wait.
  """
  use Lagrange.Platform.DataCase, async: true

  require Ash.Query

  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Lagrange.Hosting.ApplicationLiveness
  alias Lagrange.Hosting.GatewayBackend
  alias Lagrange.Hosting.OperationRecord
  alias Lagrange.Hosting.SandboxRecord
  alias Lagrange.Hosting.Test.Generators
  alias Lagrange.Hosting.Test.Mechanism
  alias Lagrange.Hosting.Workers.ColdStartWorker
  alias Lagrange.Hosting.Workers.RestartApplication
  alias Lagrange.Hosting.Workers.StartApplication

  @stack :app_failure

  @exited_log """
  Unchecked dependencies for environment dev:
  * ash_sql (Hex package)
    the dependency does not match the requirement ">= 0.8.4 and < 1.0.0-0", got "0.7.6"
  ** (Mix) Can't continue due to errors on dependencies
  """

  @silent_log """
  Generated app app
  [info] Running AppWeb.Endpoint with Bandit 1.13.1 at 0.0.0.0:4001 (http)
  """

  setup do
    Mechanism.install(:healthy, stack: @stack)
    with_config(:lagrange_hosting, [{ApplicationLiveness, hold_ms: 0, poll_ms: 0}])
    environment = Generators.environment(target_stack: @stack)
    {:ok, environment: environment, record: running(environment)}
  end

  @tag subject: "sandbox/FR-304/S1"
  test "an application that exits after its start settles failed with its log", ctx do
    app(nil, @exited_log)

    assert :ok = perform(StartApplication, ctx.record)

    settled = reload(ctx.record)
    assert settled.state == :failed
    assert settled.failure_reason == :application_failed
    refute settled.failure_reason in ColdStartWorker.host_causes()
    assert settled.failure_detail =~ "exited"
    assert settled.failure_detail =~ "Can't continue due to errors on dependencies"
  end

  @tag subject: "sandbox/FR-304/S2"
  test "an application that never answers settles failed with its log", ctx do
    app(3_600, @silent_log)

    assert {:snooze, _seconds} = perform(RestartApplication, ctx.record)

    settled = reload(ctx.record)
    assert settled.state == :failed
    assert settled.failure_reason == :application_failed
    assert settled.failure_detail =~ "did not answer"
    assert settled.failure_detail =~ "0.0.0.0:4001"

    assert [%{failure_reason: :application_failed}] =
             OperationRecord
             |> Ash.Query.filter(sandbox_ref == ^ctx.record.id and result == :failure)
             |> Ash.read!(authorize?: false)
  end

  @tag subject: "sandbox/FR-304/S3"
  test "the gateway reports a settled application failure as a fault", ctx do
    app(nil, @exited_log)
    perform(StartApplication, ctx.record)

    assert {:ok, %{state: :failed, reported: :running, recorded: :failed}} =
             GatewayBackend.sandbox_report(ctx.environment.id)
  end

  @tag subject: "sandbox/FR-304/S4"
  test "a settled application failure is not started again", ctx do
    app(nil, @exited_log)
    perform(StartApplication, ctx.record)
    executed = Enum.count(Mechanism.calls(ctx.record), &(&1 == :execute))

    assert {:snooze, _seconds} = perform(RestartApplication, ctx.record)
    assert Enum.count(Mechanism.calls(ctx.record), &(&1 == :execute)) == executed
    assert %{state: :failed, failure_reason: :application_failed} = reload(ctx.record)
  end

  @tag scenario: "sandbox/FR-291/S1"
  test "a site its first failed restart settled is told to the operators once after 30 minutes",
       ctx do
    app(3_600, @silent_log)
    down_at = DateTime.utc_now()

    assert {:snooze, _seconds} = perform(RestartApplication, ctx.record, down_at)
    assert %{state: :failed} = reload(ctx.record)
    assert {:snooze, seconds} = perform(RestartApplication, ctx.record, down_at)
    assert seconds in 1_790..1_800
    assert down_alerts(ctx.record) == []

    down_at = DateTime.add(down_at, -31, :minute)
    assert :ok = perform(RestartApplication, ctx.record, down_at)
    assert :ok = perform(RestartApplication, ctx.record, DateTime.add(down_at, -9, :minute))

    assert [%{rule: rule}] = down_alerts(ctx.record)
    assert rule =~ "down 31 min, last failure: the application did not answer"
    refute rule =~ "0.0.0.0:4001"
  end

  @tag subject: "sandbox/FR-304/S5"
  test "one poll that finds nothing running does not settle a start failed", ctx do
    [_host, port] = String.split(ctx.record.address, ":")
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

    assert :ok = perform(StartApplication, ctx.record)
    assert reload(ctx.record).state == :running
  end

  defp listen(port) do
    {:ok, _socket} = :gen_tcp.listen(port, ip: {127, 0, 0, 1}, reuseaddr: true)
  end

  defp app(age, log) do
    probe = if age, do: "leave-it #{age}\n", else: "start-it\n"

    Mechanism.on_execute(fn
      {"sh", ["-c", script]} ->
        cond do
          script =~ "pgrep" -> %{stdout: probe}
          script =~ "tail -n" -> %{stdout: log}
          true -> nil
        end

      _other ->
        nil
    end)
  end

  defp down_alerts(record),
    do: Lagrange.Observability.firing_alerts!("site.down: #{record.id}", authorize?: false)

  defp perform(worker, record, first_down_at \\ DateTime.utc_now()) do
    args = %{
      "sandbox_id" => record.id,
      "first_down_at" => DateTime.to_iso8601(first_down_at)
    }

    worker.perform(%Oban.Job{args: args, attempt: 1, max_attempts: 1})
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

  defp reload(record), do: Ash.get!(SandboxRecord, record.id, authorize?: false)
end
