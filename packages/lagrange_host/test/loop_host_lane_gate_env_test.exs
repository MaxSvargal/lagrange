# protects: deployment/FR-458/S1, the converge writes a repository row's env into its lane-gate settings and
# `lagrange-lane-gate REPO` passes each of it to the run's unit, so the gate there picks the same database or
# toolchain as the loop checkout's runs; the heavy-queue answer `heavy seat` reads the same env, so its report names
# the heavy seats the host runs (deployment/FR-458, testing/FR-1347); every lane-gate row's settings carry
# GATEHOUSE_DB_CONNECTIONS, the seat's share of the loop cluster, and the gate unit has it (deployment/FR-581);
# a converge under `--tags lane_gate` rewrites the lane-gate entry and settings, LANE_GATE_LAND_SEATS among them,
# and leaves the account's other files alone
defmodule LagrangeHost.LoopHostLaneGateEnvTest do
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
echo "mix $* pg=${RESHER_TEST_PG:-unset} runs=${GATEHOUSE_HEAVY_RUNS:-unset} db=${GATEHOUSE_DB_CONNECTIONS:-unset}" >> "$STUB_LOG"
exit 0
|,
    "nproc" => ~S|#!/bin/sh
echo 16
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
|,
    "systemctl" => ~S|#!/bin/sh
exit 0
|
  }

  @demo %{
    "name" => "demo",
    "branch" => "develop",
    "prepush" => true,
    "env" => %{"RESHER_TEST_PG" => "container", "GATEHOUSE_HEAVY_RUNS" => "3"}
  }

  # The loop play imports the databases role before loop_host, so its defaults
  # (the cluster's figures and the loop database's limit) are the play's.
  @databases Path.join(LagrangeHost.package_roles(), "databases/defaults/main.yml")

  defp converge(
         dir,
         vars \\ %{},
         files \\ ~w(accounts_exist.yml mirrors.yml checkouts.yml),
         args \\ []
       ) do
    bin = write_bins(dir, @bins)

    play(
      dir,
      YamlElixir.read_from_file!(@databases)
      |> Map.merge(%{
        "lagrange_loop_group" => group(),
        "lagrange_loop_mirror_root" => Path.join(dir, "srv/git"),
        "lagrange_loop_mirror_owner" => user(),
        "lagrange_loop_key_owner" => user(),
        "lagrange_loop_mirror_root_group" => group(),
        "lagrange_loop_as" => Path.join(bin, "lagrange-as"),
        "lagrange_loop_pool_sudoers" => Path.join(dir, "sudoers.d/lagrange-loop-pool"),
        "lagrange_loop_canary" => Path.join(bin, "lagrange-canary"),
        "lagrange_loop_prepush" => Path.join(bin, "lagrange-prepush"),
        "lagrange_loop_lane_gate" => Path.join(bin, "lagrange-lane-gate"),
        "lagrange_loop_rehearse" => Path.join(bin, "lagrange-rehearse"),
        "lagrange_loop_browser" => Path.join(bin, "lagrange-browser"),
        "lagrange_loop_green" => Path.join(bin, "lagrange-green"),
        "lagrange_loop_deps_refresh" => Path.join(bin, "lagrange-deps-refresh"),
        "lagrange_loop_deploy" => Path.join(bin, "lagrange-deploy"),
        "lagrange_loop_stable_tag" => Path.join(bin, "lagrange-stable-tag"),
        "lagrange_loop_prepush_owner" => user(),
        "lagrange_loop_repos" => [@demo],
        "lagrange_loop_owner" => %{"name" => "dev1"}
      })
      |> Map.merge(vars),
      files,
      [{"STUB_HOMES", Path.join(dir, "homes")}, {"STUB_LOG", Path.join(dir, "log")}],
      args
    )
  end

  defp home(dir), do: Path.join([dir, "homes", "dev1"])

  defp db_line(dir, repo) do
    settings = File.read!(Path.join(home(dir), ".config/lagrange/lane-gate-#{repo}.env"))

    case Regex.run(~r/^GATEHOUSE_DB_CONNECTIONS="?([^"\n]*)"?$/m, settings) do
      [_, value] -> value
      nil -> nil
    end
  end

  defp bundle(dir) do
    lane = Path.join(dir, "lane")
    git(~w(clone -q --branch develop #{Path.join(dir, "srv/git/demo.git")} #{lane}))
    File.write!(Path.join(lane, "edit.txt"), "the lane's edit\n")
    git(~w(add edit.txt), cd: lane)
    tree = git(~w(write-tree), cd: lane)
    git(~w(reset -q), cd: lane)
    commit = git(["commit-tree", tree, "-p", "HEAD", "-m", "lane tree"], cd: lane)
    git(["update-ref", "refs/lane-gate/t", commit], cd: lane)
    base = git(~w(rev-parse HEAD), cd: lane)
    path = Path.join(dir, "tree.bundle")
    git(["bundle", "create", path, "#{base}..refs/lane-gate/t"], cd: lane)
    path
  end

  defp entry(dir, bundle) do
    System.cmd(
      "sh",
      ["-c", ~S|exec "$0" demo < "$1"|, Path.join(dir, "bin/lagrange-lane-gate"), bundle],
      stderr_to_stdout: true,
      env: [
        {"HOME", home(dir)},
        {"GIT_CONFIG_GLOBAL", "/dev/null"},
        {"GIT_CONFIG_SYSTEM", "/dev/null"},
        {"STUB_LOG", Path.join(dir, "log")},
        {"PATH", Path.join(dir, "bin") <> ":" <> System.get_env("PATH")}
      ]
    )
  end

  setup_all do
    once(__MODULE__, fn dir ->
      seed_mirror(dir)
      {out, 0} = converge(dir)
      %{first_converge: out}
    end)
  end

  setup context, do: copy(context)

  @tag scenario: "deployment/FR-458/S1"
  test "the settings carry the row's env and the gate unit has it", %{
    tmp_dir: dir,
    first_converge: first
  } do
    settings = File.read!(Path.join(home(dir), ".config/lagrange/lane-gate-demo.env"))
    assert settings =~ ~r/^RESHER_TEST_PG=container$/m, first

    File.write!(Path.join(dir, "log"), "")
    assert {out, 0} = entry(dir, bundle(dir))
    assert File.read!(Path.join(dir, "log")) =~ "mix precommit pg=container", out
  end

  defp settings(dir, repo),
    do: File.read!(Path.join(home(dir), ".config/lagrange/lane-gate-#{repo}.env"))

  # The figure the declaration's budget gives for the rows `converge/2` plays.
  defp share(vars) do
    rows = Map.merge(%{"lagrange_loop_repos" => [@demo]}, vars)
    LagrangeHost.LoopConnections.gate_share(&rows[&1])
  end

  @tag scenario: "deployment/FR-581/S1"
  test "the defaults give each of two seats 66, and the gate unit has it", %{
    tmp_dir: dir,
    first_converge: first
  } do
    settings = settings(dir, "demo")
    assert settings =~ ~r/^GATEHOUSE_DB_CONNECTIONS="66"$/m, first
    assert share(%{}) == 66
    assert [_, names] = Regex.run(~r/^LANE_GATE_ENV=(.*)$/m, settings)
    assert "GATEHOUSE_DB_CONNECTIONS" in String.split(String.trim(names, "'"))

    File.write!(Path.join(dir, "log"), "")
    assert {out, 0} = entry(dir, bundle(dir))
    assert File.read!(Path.join(dir, "log")) =~ "mix precommit pg=container runs=3 db=66", out
  end

  test "a converge under --tags lane_gate rewrites the entry and its settings and nothing else",
       %{tmp_dir: dir, first_converge: first} do
    assert settings(dir, "demo") =~ ~r/^LANE_GATE_LAND_SEATS=1$/m, first
    profile = Path.join(home(dir), ".config/lagrange/loop_host.exs")
    assert File.exists?(profile), first
    File.rm!(profile)
    entry = Path.join(dir, "bin/lagrange-lane-gate")
    File.write!(entry, "#!/bin/sh\n")

    files = Enum.map(~w(accounts_exist.yml mirrors.yml checkouts.yml), &{&1, :imported})

    {out, 0} =
      converge(dir, %{"lagrange_loop_lane_gate_land_seats" => 0}, files, ~w(--tags lane_gate))

    assert settings(dir, "demo") =~ ~r/^LANE_GATE_LAND_SEATS=0$/m, out
    assert File.read!(entry) =~ "LANE_GATE_LAND_SEATS", out
    refute File.exists?(profile), out
  end

  # A second lane-gate row with a mirror of its own, converged in `dir`.
  defp converge_rows(dir, vars) do
    mirror = seed_mirror(dir)
    {_, 0} = System.cmd("cp", ["-R", mirror, Path.join(Path.dirname(mirror), "other.git")])
    other = %{"name" => "other", "branch" => "develop", "prepush" => true}
    vars = Map.put(vars, "lagrange_loop_repos", [@demo, other])
    {out, status} = converge(dir, vars)
    {out, status, share(vars)}
  end

  @tag scenario: "deployment/FR-581/S2"
  test "a second repository's seats divide the same cluster", %{tmp_dir: dir} do
    [two, twelve] = [Path.join(dir, "two"), Path.join(dir, "twelve")]

    [{out, 0, 33}, {out12, 0, 12}] =
      [
        Task.async(fn -> converge_rows(two, %{}) end),
        Task.async(fn ->
          converge_rows(twelve, %{"lagrange_loop_lane_gate_db_connections" => 12})
        end)
      ]
      |> Task.await_many(300_000)

    for repo <- ~w(demo other) do
      assert settings(two, repo) =~ ~r/^GATEHOUSE_DB_CONNECTIONS="33"$/m, out
      assert settings(twelve, repo) =~ ~r/^GATEHOUSE_DB_CONNECTIONS="12"$/m, out12
    end
  end

  # check-178 runs GATEHOUSE_HEAVY_RUNS=2 from its row, and its report said
  # "1 heavy seats" (dev1 gate logs of 2026-11-21).
  @tag scenario: "deployment/FR-458/S1"
  test "the heavy-queue answer runs with the row's env", %{tmp_dir: dir} do
    File.write!(Path.join(dir, "log"), "")

    assert {out, 0} =
             System.cmd(Path.join(dir, "bin/lagrange-lane-gate"), ~w(demo heavy seat --json),
               stderr_to_stdout: true,
               env: [
                 {"HOME", home(dir)},
                 {"GATEHOUSE_HEAVY_RUNS", nil},
                 {"STUB_LOG", Path.join(dir, "log")},
                 {"PATH", Path.join(dir, "bin") <> ":" <> System.get_env("PATH")}
               ]
             )

    assert File.read!(Path.join(dir, "log")) =~
             "mix gatehouse.heavy seat --json pg=container runs=3",
           out
  end

  @tag scenario: "deployment/FR-581/S1"
  test "the settings line reads 66 and the unit runs with db=66", %{
    tmp_dir: dir,
    first_converge: first
  } do
    assert db_line(dir, "demo") == "66", first

    File.write!(Path.join(dir, "log"), "")
    assert {out, 0} = entry(dir, bundle(dir))
    assert File.read!(Path.join(dir, "log")) =~ "db=66", out
  end

  @tag scenario: "deployment/FR-581/S2"
  test "a reconverge with a second mirror gives each row 33, and the inventory 12", %{
    tmp_dir: dir
  } do
    mirrors = Path.join(dir, "srv/git")
    File.cp_r!(Path.join(mirrors, "demo.git"), Path.join(mirrors, "second.git"))
    repos = [@demo, %{"name" => "second", "branch" => "develop", "prepush" => true}]

    assert {out, 0} = converge(dir, %{"lagrange_loop_repos" => repos})
    assert db_line(dir, "demo") == "33", out
    assert db_line(dir, "second") == "33", out

    assert {out, 0} =
             converge(dir, %{
               "lagrange_loop_repos" => repos,
               "lagrange_loop_lane_gate_db_connections" => 12
             })

    assert db_line(dir, "demo") == "12", out
    assert db_line(dir, "second") == "12", out
  end
end
