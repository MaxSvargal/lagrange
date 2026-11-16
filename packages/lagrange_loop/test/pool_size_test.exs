defmodule Lagrange.Loop.PoolSizeTest do
  # protects: testing/FR-060 the loop's test repo holds the run's max_cases plus the
  # reserve, so a suite of async loop tests does not queue for a connection.
  use ExUnit.Case, async: true

  @tag scenario: "testing/FR-060/S3"
  test "the loop's test repo uses the derived pool size" do
    assert Lagrange.Loop.Repo.config()[:pool_size] == Lagrange.TestKit.PoolSize.size()
  end
end
