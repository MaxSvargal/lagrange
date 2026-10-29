defmodule Lagrange.Promoted.RunTheEngineWithoutTheBuilder.PlatformApplicationTest do
  @moduledoc """
  Promoted out of the archived change run-the-engine-without-the-builder.

  `platform/FR-052` -- a product with no builder gets a job config that runs
  every package worker, merged with its own, and passes the boot checks.
  """
  use ExUnit.Case, async: true

  @packages [
    :lagrange_kernel,
    :lagrange_billing,
    :lagrange_storage,
    :lagrange_model_access,
    :lagrange_engine
  ]

  @tag scenario: "platform/FR-052/S2"
  test "the default job config runs every package worker, with the product's merged in" do
    config =
      Lagrange.Platform.Application.oban_config(Lagrange.Platform.TestRepo,
        queues: [commands: 2, stages: 3]
      )

    queues = config[:queues]

    assert config[:repo] == Lagrange.Platform.TestRepo
    assert queues[:commands] == 2
    assert queues[:stages] == 3
    assert queues[:metering_write] == 10

    missing =
      for {worker, queue} <- worker_queues(),
          not Keyword.has_key?(queues, queue),
          do: {worker, queue}

    assert missing == []

    crontab = Keyword.fetch!(config[:plugins], Oban.Plugins.Cron)[:crontab]
    assert crontab != []
    assert Enum.all?(crontab, fn {_schedule, worker} -> Code.ensure_loaded?(worker) end)
  end

  @tag scenario: "platform/FR-052/S3"
  test "a product with no builder config passes the boot checks" do
    LagrangeTestKit.Config.with_config(:lagrange_engine, %{
      Lagrange.Engine.Roles.Model =>
        Keyword.put(
          Lagrange.Engine.Config.of(Lagrange.Engine.Roles.Model),
          :verify_at_boot?,
          false
        )
    })

    assert :ok = Lagrange.Platform.Application.boot!()
  end

  defp worker_queues do
    for app <- @packages,
        {:ok, modules} = :application.get_key(app, :modules),
        module <- modules,
        not ash_oban_trigger?(module),
        Code.ensure_loaded?(module),
        function_exported?(module, :__opts__, 0),
        do: {module, Keyword.get(module.__opts__(), :queue, :default)}
  end

  defp ash_oban_trigger?(module), do: "AshOban" in Module.split(module)
end
