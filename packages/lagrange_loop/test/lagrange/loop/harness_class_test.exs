defmodule Lagrange.Loop.HarnessClassTest do
  # protects: coding-loop/FR-1590 a red whose failures are all timeouts and
  # checkout errors over many shards under memory pressure is harness: rerun
  # once, never searched, held on a second harness red.
  use ExUnit.Case, async: true

  alias Lagrange.Loop.{Config, HarnessClass}

  @ended "2026-11-27T14:05:00Z"
  @timeout "** (ExUnit.TimeoutError) test timed out after 60000ms"
  @checkout "** (DBConnection.ConnectionError) connection not available and request was dropped from queue after 2000ms"

  # rstrain41: 56 timeout and checkout failures over 19 files in 8 shards.
  defp thrash do
    failures =
      for n <- 0..55 do
        %{
          "file" => "test/unrelated_#{rem(n, 19)}_test.exs",
          "shard" => rem(n, 8) + 1,
          "message" => if(rem(n, 3) == 0, do: @checkout, else: @timeout)
        }
      end

    %{"failures" => failures, "exit" => 2, "output" => "", "ended_at" => @ended}
  end

  defp readings(percent),
    do: [
      %{"at" => "2026-11-27T13:20:00Z", "full_avg60" => 90},
      %{"at" => "2026-11-27T14:01:00Z", "full_avg60" => percent}
    ]

  @tag scenario: "coding-loop/FR-1590/S1"
  test "thrash timeouts over many shards are harness, rerun once and not searched" do
    assert {"harness", evidence} = HarnessClass.evidence(thrash(), readings(48))
    assert evidence =~ "56 failures over 19 files in 8 shards"
    assert evidence =~ "48%"
    assert {:rerun, _} = HarnessClass.judge(thrash(), readings(48))
  end

  @tag scenario: "coding-loop/FR-1590/S1"
  test "the pressure bound is the harness_pressure setting, 30 when unset" do
    assert Config.validate([])[:health][:harness_pressure] == 30
    assert {"real", _} = HarnessClass.evidence(thrash(), readings(48), harness_pressure: 50)
    assert {"harness", _} = HarnessClass.evidence(thrash(), readings(30))
  end

  @tag scenario: "coding-loop/FR-1590/S2"
  test "the same failures on a calm seat stay real, a 90% reading 45 minutes earlier aside" do
    assert {"real", evidence} = HarnessClass.evidence(thrash(), readings(2))
    assert evidence =~ "calm"
    assert {:search, _} = HarnessClass.judge(thrash(), readings(2))
  end

  @tag scenario: "coding-loop/FR-1590/S3"
  test "one assertion failure keeps the red real" do
    run = thrash()

    assertion = %{
      "file" => "test/other_test.exs",
      "shard" => 1,
      "message" => "Assertion with == failed\ncode: assert 1 == 2"
    }

    run = %{run | "failures" => run["failures"] ++ [assertion]}

    assert {"real", evidence} = HarnessClass.evidence(run, readings(48))
    assert evidence =~ "test/other_test.exs"
    assert {:search, _} = HarnessClass.judge(run, readings(48))
  end

  @tag scenario: "coding-loop/FR-1590/S3"
  test "timeouts in too few shards or files stay real" do
    run = %{thrash() | "failures" => Enum.filter(thrash()["failures"], &(&1["shard"] <= 2))}
    assert {"real", _} = HarnessClass.evidence(run, readings(48))
  end

  @tag scenario: "coding-loop/FR-10398/S4"
  test "coding-loop/FR-10398/S4 a ceiling halt at the seat's share is harness, rerun once" do
    run = %{
      thrash()
      | "exit" => 137,
        "output" =>
          "gatehouse: this VM holds 9000 MB, over its ceiling of 8192 MB (GATEHOUSE_VM_CEILING)"
    }

    assert {"harness", evidence} = HarnessClass.evidence(run, readings(48))
    assert evidence =~ "VM-ceiling"
    assert {:rerun, _} = HarnessClass.judge(run, readings(48))
  end

  @tag scenario: "coding-loop/FR-1590/S5"
  test "a second harness red is held for a person with its evidence" do
    rerun = Map.put(thrash(), "rerun_of", "rstrain41")

    assert {:hold, evidence} = HarnessClass.judge(rerun, readings(48))
    assert evidence =~ "rerun"
    assert evidence =~ "48%"
  end
end
