defmodule Ops.LaneShTest do
  @moduledoc "`verification/FR-1174`: a test lane's `sh` is dash where dash exists."
  use ExUnit.Case, async: true

  @dash Enum.find(["/bin/dash", System.find_executable("dash")], &(&1 && File.regular?(&1)))

  @tag scenario: "verification/FR-1174/S1"
  @tag skip: if(@dash, do: false, else: "no dash on this machine")
  test "a bash-only script under the lane's sh" do
    for suite <- ["ops", "packages/lagrange_host"] do
      assert {"dash\n", 0} =
               System.cmd("env", ["sh", "-c", "echo ${BASH_VERSION:-dash}"],
                 env: Ops.Lanes.suite_env(suite)
               )
    end
  end
end
