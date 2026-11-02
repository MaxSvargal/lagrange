defmodule Lagrange.ModelAccess.MaintenanceQueueTest do
  use ExUnit.Case, async: true

  alias Lagrange.Platform.Application, as: Platform

  @sweeps [
    Lagrange.Accounts.Workers.PasskeyChallengeExpiryWorker,
    Lagrange.Operators.Workers.PasskeyChallengeExpiryWorker,
    Lagrange.Accounts.ApiIdempotencyKey.AshOban.ActionWorker.Prune,
    Lagrange.Assets.Asset.AshOban.ActionWorker.Sweep
  ]

  @tag scenario: "platform/FR-071/S1"
  test "a product with no hosting queue runs the platform's sweeps on maintenance" do
    config =
      AshOban.config(
        [Lagrange.Accounts, Lagrange.Assets],
        Lagrange.Platform.oban_config(Lagrange.Platform.TestRepo)
      )

    queues = Keyword.keys(config[:queues])
    {Oban.Plugins.Cron, cron} = List.keyfind(config[:plugins], Oban.Plugins.Cron, 0)
    scheduled = Enum.map(cron[:crontab], &elem(&1, 1))

    assert :maintenance in queues
    refute :hosting_reconcile in queues

    assert for(worker <- @sweeps, do: worker.__opts__()[:queue]) ==
             List.duplicate(:maintenance, 4)

    assert Enum.all?(@sweeps, &(&1 in scheduled))
  end
end
