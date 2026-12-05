# protects: a person's account with no lane-gate seats that may act as the seats' owner runs the gate as that owner, and one that may not is refused as before (deployment/FR-1937)
defmodule LagrangeHost.LoopHostLaneGateHandoverTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @gate Path.join(LagrangeHost.priv(), "ansible/roles/loop_host/files/lagrange-lane-gate")

  defp setup_host(dir, allowed?) do
    seats = Path.join(dir, "homes/seats/.config/lagrange")
    File.mkdir_p!(seats)
    File.write!(Path.join(seats, "lane-gate-demo.env"), "LANE_GATE_LOGS=#{dir}\n")
    File.mkdir_p!(Path.join(dir, "me"))
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)

    File.write!(Path.join(bin, "sudo"), """
    #!/bin/sh
    [ "$4" = true ] && exit #{if allowed?, do: 0, else: 1}
    echo "sudo $*"
    """)

    File.chmod!(Path.join(bin, "sudo"), 0o755)
  end

  defp gate(dir, args) do
    System.cmd("bash", [@gate | args],
      stderr_to_stdout: true,
      env: [
        {"HOME", Path.join(dir, "me")},
        {"PATH", Path.join(dir, "bin") <> ":" <> System.get_env("PATH")},
        {"LAGRANGE_LANE_GATE_HOMES", Path.join(dir, "homes")},
        {"LAGRANGE_LANE_GATE_CONF", nil}
      ]
    )
  end

  @tag scenario: "deployment/FR-1937/S1"
  test "an account that may act as the seats' owner runs the gate as that owner", %{tmp_dir: dir} do
    setup_host(dir, true)

    assert {out, 0} = gate(dir, ~w(demo prepush --detach))
    assert out == "sudo -n -u seats -H -- #{@gate} demo prepush --detach\n"
  end

  @tag scenario: "deployment/FR-1937/S2"
  test "an account that may not act as the owner is refused as before", %{tmp_dir: dir} do
    setup_host(dir, false)

    assert {out, 2} = gate(dir, ~w(demo prepush --grant=person))
    assert out =~ "demo has no lane-gate seats on this host", out
    refute out =~ "sudo -n -u", out
  end
end
