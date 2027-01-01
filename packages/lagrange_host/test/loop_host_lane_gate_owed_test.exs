# protects: deployment/FR-12301/S2, one odd run of a kind is no measure of the kind's next gate
# protects: testing/FR-12282/S3, a loop that waits for a seat, the land lock or an answer owes the slice no growth
defmodule LagrangeHost.LoopHostLaneGateOwedTest do
  use ExUnit.Case, async: true

  @moduletag :linux_host
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @gate Path.join(LagrangeHost.priv(), "ansible/roles/loop_host/files/lagrange-lane-gate")
  @idle ~w(beam.smp erl_child_setup)
  @client @idle ++ ~w(bash sleep ssh tee)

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

  defp write!(path, body) do
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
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

  # {units of the slice with the anonymous MB each holds and its processes, MB still due}, rows of
  # `Gatehouse.HeavyRun.RoomGroupTest`
  @rows [
    {[{"lagrange-loop-1", 130, @client}, {"lagrange-answer-1", 148, @client ++ ["flock"]}], 0},
    {[
       {"lagrange-loop-1", 67, @client},
       {"lagrange-loop-2", 100, @client ++ ["claude"]},
       {"lagrange-loop-3", 150, @client},
       {"lagrange-loop-4", 230, @client},
       {"lagrange-answer-1", 300, @client}
     ], 1436},
    {[{"lagrange-loop-1", 100, @client ++ ["beam.smp"]}], 1436},
    {[{"lagrange-loop-1", 100, @client ++ [nil]}], 1436},
    {[{"lagrange-loop-1", 100, @idle}], 1436},
    {[{"lagrange-loop-1", 100, @client -- ["sleep"]}], 1436},
    {[{"lagrange-loop-1", 100, []}], 1436},
    {[{"lane-a", 42, @client}, {"lane-b", 1211, []}, {"lane-c", 1607, []}], 1169}
  ]

  @tag scenario: "testing/FR-12282/S3"
  test "a loop that waits owes nothing, any other owes a turn", %{tmp_dir: dir} do
    File.write!(Path.join(dir, "meminfo"), "MemAvailable:   #{90_000 * 1024} kB\n")
    slice = Path.join(dir, "cgroup/m.slice/lagrange-runs.slice")

    for {units, due} <- @rows do
      File.rm_rf!(slice)
      File.rm_rf!(Path.join(dir, "proc"))
      write!(Path.join(slice, "memory.high"), "#{40_000 * 1_048_576}\n")
      write!(Path.join(slice, "memory.current"), "#{32_000 * 1_048_576}\n")

      for {{unit, mb, names}, i} <- Enum.with_index(units) do
        names = Enum.with_index(names, 100 * (i + 1))
        write!(Path.join(slice, "#{unit}.service/memory.stat"), "anon #{mb * 1_048_576}\n")

        write!(
          Path.join(slice, "#{unit}.service/cgroup.procs"),
          Enum.map(names, fn {_, pid} -> "#{pid}\n" end)
        )

        for {name, pid} <- names,
            name,
            do: write!(Path.join(dir, "proc/#{pid}/comm"), name <> "\n")
      end

      assert admission(dir, "precommit") =~
               "less the reserve 4000 MB and #{due} MB still due to admitted runs, under the 6144 MB"
    end
  end
end
