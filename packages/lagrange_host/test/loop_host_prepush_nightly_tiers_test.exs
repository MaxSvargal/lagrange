# protects: a --nightly run of lagrange-prepush runs `mix test.tiers` after `mix prepush` only where `mix help test.tiers` exits 0 in the seat clone, otherwise it logs `tiers: none defined`, notes it on its verdict row and exits with the exit of `mix prepush` (deployment/FR-423/S1, S2)
defmodule LagrangeHost.LoopHostPrepushNightlyTiersTest do
  use ExUnit.Case, async: true

  @moduletag :local_play

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 300_000

  import LagrangeHost.LoopHostCase

  @verdict Path.expand("../priv/ansible/roles/loop_host/files/lagrange-verdict", __DIR__)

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
echo "mix $* in $(pwd)" >> "$STUB_LOG"
if [ "$1 $2" = "help test.tiers" ]; then [ -e "$STUB_TIERS" ]; exit $?; fi
if [ "$1" = test.tiers ]; then exit 1; fi
exit 0
|,
    "systemctl" => ~S|#!/bin/sh
case "$2" in list-units) exit 0 ;; is-active) exit 1 ;; esac
|,
    "systemd-run" => ~S|#!/bin/sh
while [ "${1#--}" != "$1" ]; do
  case "$1" in
    --working-directory=*) cd "${1#--working-directory=}" ;;
    --setenv=*) export "${1#--setenv=}" ;;
  esac
  shift
done
exec "$@"
|
  }

  @marked [%{"name" => "demo", "branch" => "develop", "prepush" => true}]

  defp converge(dir) do
    bin = write_bins(dir, @bins)

    play(
      dir,
      %{
        "lagrange_loop_group" => group(),
        "lagrange_loop_mirror_root" => Path.join(dir, "srv/git"),
        "lagrange_loop_mirror_owner" => user(),
        "lagrange_loop_key_owner" => user(),
        "lagrange_loop_mirror_root_group" => group(),
        "lagrange_loop_as" => Path.join(bin, "lagrange-as"),
        "lagrange_loop_pool_sudoers" => Path.join(dir, "sudoers.d/lagrange-loop-pool"),
        "lagrange_loop_canary" => Path.join(bin, "lagrange-canary"),
        "lagrange_loop_stable_tag" => Path.join(bin, "lagrange-stable-tag"),
        "lagrange_loop_prepush" => Path.join(bin, "lagrange-prepush"),
        "lagrange_loop_browser" => Path.join(bin, "lagrange-browser"),
        "lagrange_loop_lane_gate" => Path.join(bin, "lagrange-lane-gate"),
        "lagrange_loop_rehearse" => Path.join(bin, "lagrange-rehearse"),
        "lagrange_loop_green" => Path.join(bin, "lagrange-green"),
        "lagrange_loop_deps_refresh" => Path.join(bin, "lagrange-deps-refresh"),
        "lagrange_loop_deploy" => Path.join(bin, "lagrange-deploy"),
        "lagrange_loop_prepush_owner" => user(),
        "lagrange_loop_repos" => @marked,
        "lagrange_loop_owner" => %{"name" => "dev1"}
      },
      ~w(accounts_exist.yml mirrors.yml checkouts.yml),
      [{"STUB_HOMES", Path.join(dir, "homes")}, {"STUB_LOG", Path.join(dir, "log")}]
    )
  end

  defp nightly(dir, sha, tiers?) do
    stream = Path.join(dir, "verdicts.jsonl")
    tiers = Path.join(dir, "tiers")
    if tiers?, do: File.touch!(tiers)

    {_, 0} =
      System.cmd(Path.join(dir, "bin/lagrange-prepush"), ["develop", sha, "--nightly"],
        stderr_to_stdout: true,
        env: [
          {"HOME", home(dir)},
          {"GIT_CONFIG_GLOBAL", "/dev/null"},
          {"GIT_CONFIG_SYSTEM", "/dev/null"},
          {"STUB_HOMES", Path.join(dir, "homes")},
          {"STUB_LOG", Path.join(dir, "log")},
          {"STUB_TIERS", tiers},
          {"PREPUSH_VERDICT", @verdict},
          {"LAGRANGE_VERDICTS", stream},
          {"LAGRANGE_PREPUSH_POLL", "0.1"},
          {"PATH", Path.join(dir, "bin") <> ":" <> System.get_env("PATH")}
        ]
      )

    short = String.slice(sha, 0, 8)
    logs = Path.join(home(dir), "loops/logs")

    %{
      code: logs |> Path.join("prepush-#{short}.exit") |> File.read!() |> String.trim(),
      log: logs |> Path.join("prepush-#{short}.log") |> File.read!(),
      calls: dir |> Path.join("log") |> File.read!() |> String.split("\n", trim: true),
      verdict:
        stream
        |> File.read!()
        |> String.split("\n", trim: true)
        |> Enum.map(&Jason.decode!/1)
        |> Enum.find(&(&1["row"] == "verdict"))
    }
  end

  defp home(dir), do: Path.join([dir, "homes", "dev1"])

  setup_all do
    once(__MODULE__, fn dir ->
      seed_mirror(dir)
      {_, 0} = converge(dir)
      %{}
    end)
  end

  setup context do
    %{tmp_dir: dir} = copy(context)
    %{tmp_dir: dir, sha: git(~w(rev-parse develop), cd: Path.join(dir, "srv/git/demo.git"))}
  end

  describe "deployment/FR-423/S1" do
    @describetag scenario: "deployment/FR-423/S1"

    # guards: a nightly of a product with no test.tiers task ended 1 on a green tree (2026-11-17, `mix test.tiers` undefined)
    test "a product without tiers is green on a green tree and says so", %{tmp_dir: dir, sha: sha} do
      run = nightly(dir, sha, false)

      assert run.code == "0", run.log
      assert run.log =~ "tiers: none defined", run.log
      refute Enum.any?(run.calls, &(&1 =~ ~r/^mix test\.tiers /)), Enum.join(run.calls, "\n")
      assert run.verdict["exit"] == 0
      assert run.verdict["note"] =~ "tiers: none defined"
    end
  end

  describe "deployment/FR-423/S2" do
    @describetag scenario: "deployment/FR-423/S2"

    test "a product with tiers runs them after the prepush and a red tier is the run's exit",
         %{tmp_dir: dir, sha: sha} do
      run = nightly(dir, sha, true)

      assert run.code == "1", run.log
      refute run.log =~ "tiers: none defined", run.log
      prepush = Enum.find_index(run.calls, &(&1 =~ ~r/^mix prepush /))
      tiers = Enum.find_index(run.calls, &(&1 =~ ~r/^mix test\.tiers /))
      assert prepush && tiers && prepush < tiers, Enum.join(run.calls, "\n")
      assert run.verdict["exit"] == 1
    end
  end
end
