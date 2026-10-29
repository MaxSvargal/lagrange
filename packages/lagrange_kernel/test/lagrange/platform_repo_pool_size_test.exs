defmodule Lagrange.Platform.Repo.PoolSizeTest do
  @moduledoc "`deployment/FR-030`: the database pool covers every holder of a connection."
  use ExUnit.Case, async: true

  alias Lagrange.Platform.Repo.PoolSize

  @tag scenario: "deployment/FR-030/S1"
  test "the derived pool counts requests, job slots and stage slots" do
    queues = [default: 10, capture: [limit: 4], paused: false]
    assert PoolSize.default(schedulers: 8, queues: queues, stages: 10) == 16 + 14 + 10
  end

  @tag scenario: "deployment/FR-030/S1/gathered-queues"
  test "the derived pool counts the gathered queues beside the product's own" do
    LagrangeTestKit.Config.with_config(:pool_size_test_app, [{Oban, queues: [mine: 3]}])

    gathered = Lagrange.Platform.Application.oban_config(nil)[:queues]
    assert gathered != []

    gathered_slots =
      Enum.sum(
        for {_queue, limit} <- gathered, do: if(is_list(limit), do: limit[:limit], else: limit)
      )

    assert PoolSize.default(otp_app: :pool_size_test_app, schedulers: 1, stages: 0) ==
             2 + 3 + gathered_slots
  end

  @tag scenario: "deployment/FR-030/S3"
  test "a server without room for a second pool is named" do
    assert PoolSize.shortfall(40, %{max: 100, reserved: 3, open: 40}) == nil

    message = PoolSize.shortfall(60, %{max: 100, reserved: 3, open: 60})
    assert message =~ "opens 60 connections"
    assert message =~ "37 free"
  end
end
