defmodule Lagrange.Tenancy.ReconcileScheduleTest do
  @moduledoc """
  The sweep runs as often as the refusal says it does (017 `FR-052`):
  `Lagrange.Tenancy.crontab/0`, which a product schedules, agrees with
  `Lagrange.Tenancy.stranded_sweep_minutes/0`, which the refusal reads.
  """
  use ExUnit.Case, async: true

  @tag subject: "Lagrange.Tenancy/crontab-entry-matches-interval-refusal"
  test "the crontab entry matches the interval the refusal promises" do
    expected = "*/#{Lagrange.Tenancy.stranded_sweep_minutes()} * * * *"

    assert {expected, Lagrange.Tenancy.Workers.TenancyReconciler} in Lagrange.Tenancy.crontab()
  end
end
