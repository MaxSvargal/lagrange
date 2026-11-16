# guards: the runner's commands of `mix lagrange.loop` (run --loop, watch, plan, deploy
# --staging) set GATEHOUSE_ACTOR=runner in the node's environment and never restored it, so a
# test that ran one left every later test of the node acting as the runner: the orchestrator's
# ledger writes were refused under some seeds (seed 872048 failed four orchestrator tests).
defmodule Lagrange.Loop.RunnerActorEnvTest do
  use Lagrange.Loop.Case, async: false

  test "a runner's command leaves GATEHOUSE_ACTOR in the node as it found it", %{dir: dir} do
    before = System.get_env("GATEHOUSE_ACTOR")

    assert before != "runner",
           "the suite runs as the runner already, so this test cannot tell a leak"

    root = repo!(dir, %{"draft" => unplanned()})

    # A product with no staging host: `deploy --staging` acts as the runner, then raises.
    File.cd!(root, fn ->
      assert_raise Mix.Error, ~r/no staging host/, fn ->
        ExUnit.CaptureIO.capture_io(fn ->
          Mix.Tasks.Lagrange.Loop.run(["deploy", "--staging", "--by", "orchestrator"])
        end)
      end
    end)

    assert System.get_env("GATEHOUSE_ACTOR") == before
  end
end
