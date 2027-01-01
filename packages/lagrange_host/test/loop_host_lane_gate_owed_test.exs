# protects: deployment/FR-12301/S2, one odd run of a kind is no measure of the kind's next gate
defmodule LagrangeHost.LoopHostLaneGateOwedTest do
  use ExUnit.Case, async: true

  @moduletag :linux_host
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @gate Path.join(LagrangeHost.priv(), "ansible/roles/loop_host/files/lagrange-lane-gate")

  setup %{tmp_dir: dir} do
    File.mkdir_p!(Path.join(dir, "bin"))
    File.mkdir_p!(Path.join(dir, "logs"))

    File.write!(Path.join(dir, "bin/systemctl"), """
    #!/bin/sh
    case "$*" in *"ControlGroup --value lagrange-runs.slice") echo /m.slice/lagrange-runs.slice ;; esac
    """)

    File.chmod!(Path.join(dir, "bin/systemctl"), 0o755)
    File.write!(Path.join(dir, "loadavg"), "0.10 0.10 0.10 1/100 1234\n")
    File.write!(Path.join(dir, "meminfo"), "MemAvailable:   #{9000 * 1024} kB\n")

    File.write!(Path.join(dir, "demo.env"), """
    LANE_GATE_LOGS=#{Path.join(dir, "logs")}
    LANE_GATE_CLONE=#{Path.join(dir, "clone")}
    LANE_GATE_SEATS=3
    LANE_GATE_COST_PER_CPU=0
    """)
  end

  defp admission(dir, gate) do
    {out, _} =
      System.cmd("bash", [@gate, "demo", "admission", gate],
        env: [
          {"LAGRANGE_LANE_GATE_CONF", Path.join(dir, "demo.env")},
          {"PATH", Path.join(dir, "bin") <> ":" <> System.get_env("PATH")},
          {"LAGRANGE_LANE_GATE_LOADAVG", Path.join(dir, "loadavg")},
          {"LAGRANGE_LANE_GATE_MEMINFO", Path.join(dir, "meminfo")},
          {"LAGRANGE_LANE_GATE_CGROUP_ROOT", Path.join(dir, "cgroup")},
          {"LANE_GATE_PROC_ROOT", Path.join(dir, "proc")}
        ],
        stderr_to_stdout: true
      )

    out
  end

  @tag scenario: "deployment/FR-12301/S2"
  test "one odd run of a kind holds no new gate of it off, two do", %{tmp_dir: dir} do
    for {odd, answer} <- [
          {2, "under the peak 18369 MB of demo precommit"},
          {1, "admit precommit"}
        ] do
      rows =
        for {mb, n} <-
              Enum.with_index(List.duplicate(18_369, odd) ++ List.duplicate(3300, 19 - odd)),
            do: "1764900000\tdemo\told-#{n}\tt\t0\t19000\t#{mb}\t10\t20\t0\t0\tprecommit\n"

      File.write!(Path.join(dir, "logs/runs.tsv"), rows)
      assert admission(dir, "precommit") =~ answer
    end
  end
end
