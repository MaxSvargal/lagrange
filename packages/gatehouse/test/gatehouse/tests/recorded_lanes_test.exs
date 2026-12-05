defmodule Gatehouse.Tests.RecordedLanesTest do
  @moduledoc """
  `Gatehouse.Tests.Lanes.recorded/2`: every lane gets the run file, and a lane that names test
  files also gets `LAGRANGE_TEST_KIT_MOUNT=0`, so the kit mounts no derived suite whose tests
  would pass with no record.
  """
  use ExUnit.Case, async: true
  # guards: an affected lane that names test files runs no mounted suite outside its selection

  alias Gatehouse.Tests.Lanes

  test "a lane naming files mounts nothing; a whole-package lane and a script lane mount" do
    lanes = [
      {"named", "packages/a", ["--exclude", "slow", "test/a/b_test.exs"], [{"K", "v"}]},
      {"whole", "packages/a", ["--exclude", "slow"], []},
      {"script", "ops", {:script, "bin/check"}, []}
    ]

    [named, whole, script] = Lanes.recorded(lanes, %{run: "/tmp/run.etf"})

    assert {"named", _, _, env} = named
    assert {"GATEHOUSE_TEST_PASSES", "/tmp/run.etf"} in env
    assert {"LAGRANGE_TEST_KIT_MOUNT", "0"} in env
    assert {"K", "v"} in env

    for {_, _, _, env} <- [whole, script] do
      assert {"GATEHOUSE_TEST_PASSES", "/tmp/run.etf"} in env
      refute List.keymember?(env, "LAGRANGE_TEST_KIT_MOUNT", 0)
    end
  end
end
