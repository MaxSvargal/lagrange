# protects: deployment/FR-1587/S1 and S2, the loop_host role renders the CPU pressure bound, the two fallback peaks and
# the memory reserve into every lane-gate env file, and fails the play on a value out of range, naming the variable;
# deployment/FR-9175/S1, the same for the memory pressure bound
defmodule LagrangeHost.LoopHostLaneGatePressureEnvTest do
  use ExUnit.Case, async: true

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 300_000

  import LagrangeHost.LoopHostCase

  @bins %{
    "getent" => ~S|#!/bin/sh
echo "$2:x:$(id -u):$(id -g):$2:$STUB_HOMES/$2:/bin/sh"
|,
    "lagrange-as" => ~S|#!/bin/sh
while [ "${1#-}" != "$1" ]; do f=$1; shift; [ "$f" = -s ] && exec "$@"; done
shift
exec "$@"
|,
    "mix" => ~S|#!/bin/sh
exit 0
|,
    "nproc" => ~S|#!/bin/sh
echo 32
|,
    "systemd-run" => ~S|#!/bin/sh
exit 0
|,
    "systemctl" => ~S|#!/bin/sh
exit 0
|
  }

  defp converge(dir, vars) do
    bin = write_bins(dir, @bins)

    play(
      dir,
      Map.merge(
        %{
          "lagrange_loop_group" => group(),
          "lagrange_loop_mirror_root" => Path.join(dir, "srv/git"),
          "lagrange_loop_mirror_owner" => user(),
          "lagrange_loop_key_owner" => user(),
          "lagrange_loop_mirror_root_group" => group(),
          "lagrange_loop_as" => Path.join(bin, "lagrange-as"),
          "lagrange_loop_pool_sudoers" => Path.join(dir, "sudoers.d/lagrange-loop-pool"),
          "lagrange_loop_prepush" => Path.join(bin, "lagrange-prepush"),
          "lagrange_loop_lane_gate" => Path.join(bin, "lagrange-lane-gate"),
          "lagrange_loop_rehearse" => Path.join(bin, "lagrange-rehearse"),
          "lagrange_loop_browser" => Path.join(bin, "lagrange-browser"),
          "lagrange_loop_green" => Path.join(bin, "lagrange-green"),
          "lagrange_loop_deps_refresh" => Path.join(bin, "lagrange-deps-refresh"),
          "lagrange_loop_deploy" => Path.join(bin, "lagrange-deploy"),
          "lagrange_loop_stable_tag" => Path.join(bin, "lagrange-stable-tag"),
          "lagrange_loop_prepush_owner" => user(),
          "lagrange_loop_repos" => [%{"name" => "demo", "branch" => "develop", "prepush" => true}],
          "lagrange_loop_owner" => %{"name" => "dev1"}
        },
        vars
      ),
      ~w(accounts_exist.yml mirrors.yml checkouts.yml),
      [{"STUB_HOMES", Path.join(dir, "homes")}, {"STUB_LOG", Path.join(dir, "log")}]
    )
  end

  defp settings(dir, name),
    do: Path.join([dir, "homes", "dev1", ".config/lagrange", name])

  @tag scenario: "deployment/FR-1587/S1"
  test "the defaults render", %{tmp_dir: dir} do
    seed_mirror(dir)
    {out, 0} = converge(dir, %{})

    lane_gate = File.read!(settings(dir, "lane-gate-demo.env"))
    assert lane_gate =~ ~r/^LANE_GATE_CPU_PRESSURE=20$/m, out
    assert lane_gate =~ ~r/^LANE_GATE_PEAK_MB_LIGHT=6144$/m, out
    assert lane_gate =~ ~r/^LANE_GATE_PEAK_MB_HEAVY=8192$/m, out
    assert lane_gate =~ ~r/^LANE_GATE_MEM_RESERVE_MB=4096$/m, out
  end

  @tag scenario: "deployment/FR-1587/S2"
  test "a bad bound fails the play before the env files, naming the variable", %{tmp_dir: dir} do
    seed_mirror(dir)

    for {name, value} <- [
          {"lagrange_loop_lane_gate_cpu_pressure", 0},
          {"lagrange_loop_lane_gate_cpu_pressure", 101},
          {"lagrange_loop_lane_gate_peak_mb_heavy", "big"},
          {"lagrange_loop_lane_gate_peak_mb_light", 0},
          {"lagrange_loop_lane_gate_mem_reserve_mb", "1.5"}
        ] do
      {out, status} = converge(dir, %{name => value})

      assert status != 0, out
      assert out =~ name, out
      refute File.exists?(settings(dir, "lane-gate-demo.env")), out
    end
  end

  @tag scenario: "deployment/FR-9175/S1"
  test "the memory pressure bound renders and a bad one fails the play", %{tmp_dir: dir} do
    seed_mirror(dir)

    for value <- [0, 101, "high"] do
      {out, status} = converge(dir, %{"lagrange_loop_lane_gate_mem_full_avg10" => value})

      assert status != 0, out
      assert out =~ "lagrange_loop_lane_gate_mem_full_avg10", out
      refute File.exists?(settings(dir, "lane-gate-demo.env")), out
    end

    {out, 0} = converge(dir, %{})

    assert File.read!(settings(dir, "lane-gate-demo.env")) =~ ~r/^LANE_GATE_MEM_FULL_AVG10=5$/m,
           out
  end
end
