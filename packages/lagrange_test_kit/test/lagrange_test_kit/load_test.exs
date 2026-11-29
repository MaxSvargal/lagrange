defmodule LagrangeTestKit.LoadTest do
  @moduledoc "`testing/FR-1484`, `testing/FR-1485`: the host load a run waits by."
  # protects: test waits scaled by the host load: a loaded host stretches waits,
  # never a stated ceiling, and an idle host keeps them as written
  use ExUnit.Case, async: true

  alias LagrangeTestKit.Load

  @tag scenario: "testing/FR-1484/S1"
  test "the factor is load per CPU, at least 1 and at most 8" do
    assert Load.compute(48.0, 16) == 3.0
    assert Load.compute(4.0, 16) == 1.0
    assert Load.compute(400.0, 16) == 8.0
    assert Load.compute(nil, 16) == 1.0
    assert Load.compute(10.0, nil) == 1.0
    assert Load.compute(10.0, 0) == 1.0
  end

  @tag scenario: "testing/FR-1484/S2"
  test "the load is the larger of the 1 and 5 minute averages, on Linux and macOS" do
    assert Load.parse("41.83 48.81 48.15 12/3400 99\n") == 48.81
    assert Load.parse("{ 74.91 59.24 49.71 }\n") == 74.91
    assert Load.parse("garbage") == nil
    assert Load.parse(nil) == nil
  end

  @tag scenario: "testing/FR-1484/S3"
  test "the host reading is bounded and names the load and CPUs it came from" do
    host = Load.measure()
    assert host.factor >= 1.0 and host.factor <= 8.0
    assert is_integer(host.cpus) and host.cpus > 0
    assert host.factor == Load.compute(host.load, host.cpus)
  end

  @tag scenario: "testing/FR-1485/S1"
  test "ExUnit waits are scaled from their defaults; refute_receive_timeout is kept" do
    opts = Load.exunit([timeout: 180_000, refute_receive_timeout: 100, max_cases: 4], 2.5)

    assert opts[:timeout] == 450_000
    assert opts[:assert_receive_timeout] == 250
    assert opts[:refute_receive_timeout] == 100
    assert opts[:max_cases] == 4
    assert Load.exunit([timeout: :infinity], 3.0)[:timeout] == :infinity
  end

  @tag scenario: "testing/FR-1485/S2"
  test "repo waits are scaled from their DBConnection defaults; the pool size is kept" do
    opts = Load.repo([queue_target: 2_000, queue_interval: 10_000, pool_size: 10], 2.0)

    assert opts[:queue_target] == 4_000
    assert opts[:queue_interval] == 20_000
    assert opts[:timeout] == 30_000
    assert opts[:connect_timeout] == 10_000
    assert opts[:ownership_timeout] == 240_000
    assert opts[:pool_size] == 10
  end

  @tag scenario: "testing/FR-1485/S3"
  test "an idle host keeps every wait as written" do
    assert Load.exunit([timeout: 180_000, assert_receive_timeout: 500], 1.0) ==
             [timeout: 180_000, assert_receive_timeout: 500]

    assert Load.scale(15_000, 1.0) == 15_000
  end

  @tag scenario: "testing/FR-1485/S4"
  test "the run line names the factor and where it came from" do
    assert Load.line(%{factor: 3.0, load: 48.0, cpus: 16}) ==
             "test waits x3.0 (load 48.0 on 16 CPUs)"

    assert Load.line(%{factor: 1.0, load: nil, cpus: nil}) == "test waits x1.0 (no load reading)"
  end

  @tag scenario: "testing/FR-1484/S4"
  test "the run's factor is read once and kept" do
    assert Load.factor() == Load.factor()
    assert Load.factor() >= 1.0
  end
end
