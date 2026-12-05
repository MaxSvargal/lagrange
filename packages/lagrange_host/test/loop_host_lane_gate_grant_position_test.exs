defmodule LagrangeHost.LoopHostLaneGateGrantPositionTest do
  use ExUnit.Case, async: true

  # guards: 8d0bec39ff, the lane gate read --grant=HOLDER only among the trailing options and refused a grant named before the gate

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @gate Path.join(LagrangeHost.priv(), "ansible/roles/loop_host/files/lagrange-lane-gate")

  defp gate(dir, args) do
    System.cmd("bash", [@gate, "demo" | args],
      stderr_to_stdout: true,
      env: [{"LAGRANGE_LANE_GATE_CONF", Path.join(dir, "absent.env")}]
    )
  end

  test "a held grant passes in any position", %{tmp_dir: dir} do
    for args <- [
          ["--grant=person", "prepush", "--wait", "--commit=abcdef0"],
          ["prepush", "--grant=loop-train", "--wait", "--commit=abcdef0"],
          ["prepush", "--wait", "--grant=orchestrator", "--commit=abcdef0"],
          ["prepush", "--wait", "--commit=abcdef0", "--grant=loop-verdict"]
        ] do
      assert {out, 2} = gate(dir, args), inspect(args)
      assert out =~ "absent.env", inspect(args)
    end
  end

  test "a missing or unknown grant is refused with 77", %{tmp_dir: dir} do
    for args <- [
          ["prepush", "--wait", "--commit=abcdef0"],
          ["--grant=lane", "prepush", "--wait"],
          ["prepush", "--grant=", "--wait"],
          ["prepush", "--wait", "--grant=agent"]
        ] do
      assert {out, 77} = gate(dir, args), inspect(args)
      assert out =~ "no prepush grant", inspect(args)
    end
  end
end
