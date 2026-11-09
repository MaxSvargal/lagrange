defmodule Gatehouse.BudgetDiskTest do
  @moduledoc "`testing/FR-1057/S5`: the disk bounds the lanes."
  use ExUnit.Case, async: true

  alias Gatehouse.Budget

  @gib 1024 * 1024 * 1024

  @tag scenario: "testing/FR-1057/S5"
  test "room for two lanes above the floor runs two, though memory and CPU allow eight" do
    inputs = %{
      cpus: 32,
      total: 64 * @gib,
      available: 64 * @gib,
      disk: 10 * @gib,
      docker: nil,
      db_connections: nil
    }

    plan = Budget.plan(inputs, cost: @gib, reserve: 0, disk_floor: 8 * @gib, disk_cost: @gib)

    assert plan.units == 2
    assert plan.reason =~ "disk-bound"

    unbounded = Budget.plan(Map.put(inputs, :disk, nil), cost: @gib, reserve: 0)
    assert unbounded.units > 2
  end
end
