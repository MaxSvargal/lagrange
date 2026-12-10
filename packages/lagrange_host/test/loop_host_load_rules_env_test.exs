# protects: deployment/FR-539/S1 to S3, the loop_host role renders the load per CPU and the effective cores into the
# lane-gate and prepush settings, and fails the play on a value out of range, naming the variable
defmodule LagrangeHost.LoopHostLoadRulesEnvTest do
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

  defp env_files(dir),
    do: Enum.map(~w(lane-gate-demo.env prepush-demo.env prepush.env), &settings(dir, &1))

  @tag scenario: "deployment/FR-539/S1"
  test "a host with steal sets the load per CPU and the cores", %{tmp_dir: dir} do
    seed_mirror(dir)

    {out, 0} =
      converge(dir, %{"lagrange_loop_load_per_cpu" => 1.5, "lagrange_loop_effective_cores" => 17})

    lane_gate = File.read!(settings(dir, "lane-gate-demo.env"))
    assert lane_gate =~ ~r/^LANE_GATE_LOAD_PER_CPU=1\.5$/m, out
    assert lane_gate =~ ~r/^LANE_GATE_LOAD_CORES=17$/m, out

    for name <- ~w(prepush-demo.env prepush.env) do
      prepush = File.read!(settings(dir, name))
      assert prepush =~ ~r/^GATEHOUSE_LOAD_PER_CPU=1\.5$/m, out
      assert prepush =~ ~r/^GATEHOUSE_SEAT_CPUS=17$/m, out
    end
  end

  @tag scenario: "deployment/FR-539/S2"
  test "the defaults measure the cores", %{tmp_dir: dir} do
    seed_mirror(dir)
    {out, 0} = converge(dir, %{})

    lane_gate = File.read!(settings(dir, "lane-gate-demo.env"))
    assert lane_gate =~ ~r/^LANE_GATE_LOAD_PER_CPU=1\.5$/m, out
    assert lane_gate =~ ~r/^LANE_GATE_LOAD_CORES=0$/m, out

    for name <- ~w(prepush-demo.env prepush.env) do
      prepush = File.read!(settings(dir, name))
      assert prepush =~ ~r/^GATEHOUSE_LOAD_PER_CPU=1\.5$/m, out
      refute prepush =~ "GATEHOUSE_SEAT_CPUS", out
    end
  end

  @tag scenario: "deployment/FR-539/S3"
  test "a bad value fails the play before the settings, naming the variable", %{tmp_dir: dir} do
    seed_mirror(dir)

    for {name, value} <- [
          {"lagrange_loop_load_per_cpu", 0},
          {"lagrange_loop_effective_cores", "many"}
        ] do
      {out, status} = converge(dir, %{name => value})

      assert status != 0, out
      assert out =~ name, out
      refute Enum.any?(env_files(dir), &File.exists?/1), out
    end
  end
end
