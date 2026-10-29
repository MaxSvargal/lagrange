defmodule Gatehouse.BudgetTest do
  use ExUnit.Case, async: true

  alias Gatehouse.Budget

  @gb 1024 * 1024 * 1024

  defp inputs(overrides) do
    Map.merge(
      %{cpus: 14, total: 16 * @gb, available: 9 * @gb, docker: nil, db_connections: nil},
      overrides
    )
  end

  @tag scenario: "testing/FR-901/S1"
  test "memory bounds the lanes before CPU does, and the cases spread over them" do
    plan = Budget.plan(inputs(%{}), cost: div(3 * @gb, 2), reserve: 2 * @gb)

    assert %{units: 4, cases: 5} = plan
    assert plan.reason =~ "lanes 4 (mem-bound: 9.0 GB free - 2.0 GB reserve / 1.5 GB per lane)"
    assert plan.reason =~ "cases 5 each of 21"
  end

  test "with room to spare CPU bounds the lanes at four cases each at least" do
    plan = Budget.plan(inputs(%{available: 64 * @gb}), cost: @gb, reserve: 2 * @gb)
    assert %{units: 5, cases: 4} = plan
    assert plan.reason =~ "cpu-bound"
  end

  @tag scenario: "testing/FR-901/S4"
  test "a busy CPU bounds the lanes by its idle share, not by its schedulers" do
    plan = Budget.plan(inputs(%{available: 64 * @gb, idle: 0.5}), cost: @gb, reserve: 2 * @gb)
    assert %{units: 2, cases: 5} = plan
    assert plan.reason =~ "7 of 14 schedulers idle, 10 cases"
  end

  test "the Docker VM, the DB's connections and the lanes to run bound it too" do
    docker =
      Budget.plan(inputs(%{available: 64 * @gb, docker: %{memory: div(3 * @gb, 2), cpus: 4}}),
        cost: @gb,
        reserve: 0
      )

    assert %{units: 3} = docker
    assert docker.reason =~ "docker-bound"

    assert %{cases: 5, units: 2} =
             Budget.plan(inputs(%{available: 64 * @gb, db_connections: 20}),
               cost: @gb,
               reserve: 0
             )

    assert %{units: 2, cases: 10} =
             Budget.plan(inputs(%{available: 64 * @gb}), cost: @gb, reserve: 0, want: 2)
  end

  @tag scenario: "testing/FR-901/S2"
  test "pins override the machine" do
    plan = Budget.plan(inputs(%{available: 0}), cost: @gb, reserve: 0, units: 3, total: 12)
    assert %{units: 3, cases: 4} = plan
    assert plan.reason == "lanes 3 (pinned), cases 4 each of 12, pinned"
  end

  test "no free memory still runs one lane" do
    assert %{units: 1, cases: 21} =
             Budget.plan(inputs(%{available: @gb}), cost: @gb, reserve: 2 * @gb)
  end

  test "this machine's inputs read" do
    assert %{cpus: cpus, available: available} = Budget.inputs()
    assert cpus == System.schedulers_online()
    assert is_integer(available) and available > 0
  end
end
