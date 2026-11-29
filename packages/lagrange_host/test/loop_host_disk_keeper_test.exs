defmodule LagrangeHost.LoopHostDiskKeeperTest do
  # protects: deployment/FR-1673 the hourly disk keeper empties the apt cache,
  # prunes the build cache and dangling images of every container engine, removes
  # old core dumps and old logs and keeps new ones, goes on past a failed step, and
  # the loop_host role installs it with an hourly timer; coding-loop/FR-1908 the
  # health service passes the role's disk floor.
  use ExUnit.Case, async: true

  import LagrangeHost.LoopHostCase, only: [play: 4, user: 0]

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @role Path.join(LagrangeHost.package_roles(), "loop_host")
  @keeper Path.join(@role, "files/lagrange-disk-keeper")

  @bins %{
    "apt-get" => ~S|#!/bin/sh
echo "apt-get $*" >> "$STUB_LOG"
|,
    "docker" => ~S|#!/bin/sh
echo "docker $* on $DOCKER_HOST" >> "$STUB_LOG"
[ -z "$STUB_DOCKER_FAILS" ]
|,
    "df" => ~S|#!/bin/sh
echo "Filesystem 1M-blocks Used Available Capacity Mounted"
echo "/dev/x 1000 900 100 90% /"
|
  }

  defp days_ago(path, days) do
    stamp = DateTime.utc_now() |> DateTime.add(-days * 86_400) |> Calendar.strftime("%Y%m%d%H%M")
    {_, 0} = System.cmd("touch", ["-t", stamp, path])
  end

  defp file!(dir, name, days) do
    path = Path.join(dir, name)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, "x")
    days_ago(path, days)
    path
  end

  # A run directory with the system engine's socket and one rootless one; a unix
  # socket path must stay short, so it lives under the host's temp dir.
  defp run_dir! do
    run = Path.join(System.tmp_dir!(), "dk#{System.unique_integer([:positive])}")
    File.mkdir_p!(Path.join(run, "user/1000"))
    on_exit(fn -> File.rm_rf!(run) end)

    for sock <- [Path.join(run, "docker.sock"), Path.join(run, "user/1000/docker.sock")] do
      {:ok, _} = :gen_tcp.listen(0, [:binary, ifaddr: {:local, String.to_charlist(sock)}])
    end

    run
  end

  defp keep!(dir, env \\ []) do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)

    for {name, body} <- @bins do
      File.write!(Path.join(bin, name), body)
      File.chmod!(Path.join(bin, name), 0o755)
    end

    log = Path.join(dir, "log")
    File.touch!(log)
    cores = Path.join(dir, "cores")
    File.mkdir_p!(cores)

    System.cmd(
      @keeper,
      ["--logs", Path.join(dir, "logs"), "--logs", Path.join(dir, "missing")],
      env:
        [
          {"PATH", bin <> ":" <> System.get_env("PATH")},
          {"STUB_LOG", log},
          {"LAGRANGE_DISK_KEEPER_RUN", run_dir!()},
          {"LAGRANGE_DISK_KEEPER_CORES", cores}
        ] ++ env,
      stderr_to_stdout: true
    )
  end

  @tag scenario: "deployment/FR-1673/S1"
  test "one pass empties the apt cache, prunes each engine, and drops old cores and logs only",
       %{tmp_dir: dir} do
    old_log = file!(dir, "logs/a/old.log", 20)
    new_log = file!(dir, "logs/new.log", 2)
    old_text = file!(dir, "logs/old.md", 20)
    old_core = file!(dir, "cores/core.1", 5)
    new_core = file!(dir, "cores/core.2", 1)

    {out, 0} = keep!(dir)

    refute File.exists?(old_log)
    refute File.exists?(old_core)
    for kept <- [new_log, old_text, new_core], do: assert(File.exists?(kept), kept)

    log = File.read!(Path.join(dir, "log"))
    assert log =~ "apt-get clean"
    assert log =~ ~r|docker builder prune --force on unix://\S+/docker.sock\n|
    assert log =~ ~r|docker image prune --force on unix://\S+/user/1000/docker.sock\n|
    assert length(Regex.scan(~r/docker builder prune/, log)) == 2
    refute log =~ ~r/volume|container|--all/

    for step <- ["apt cache", "core dumps in", "logs in #{dir}/logs"],
        do: assert(out =~ ~r/freed -?\d+ MiB: #{Regex.escape(step)}/, out)

    assert out =~ "free 100 MiB of 1000 MiB on /"
  end

  @tag scenario: "deployment/FR-1673/S2"
  test "a failed step is a journal warning, the others still run, and the pass exits 1",
       %{tmp_dir: dir} do
    old_log = file!(dir, "logs/old.log", 20)

    {out, 1} = keep!(dir, [{"STUB_DOCKER_FAILS", "1"}])

    assert out =~ ~r/<4>lagrange-disk-keeper: container cache of \S+ failed/
    refute File.exists?(old_log)
    refute File.read!(Path.join(dir, "log")) =~ "image prune"
  end

  @tag :local_play
  @tag timeout: 300_000
  @tag scenario: "deployment/FR-1673/S3"
  test "the role installs the keeper, its service and its hourly timer, and the health floor",
       %{tmp_dir: dir} do
    units = Path.join(dir, "units")
    File.mkdir_p!(units)
    keeper = Path.join(dir, "bin/lagrange-disk-keeper")
    File.mkdir_p!(Path.dirname(keeper))

    {out, 0} =
      play(
        dir,
        %{
          "lagrange_disk_keeper" => keeper,
          "lagrange_disk_keeper_units" => units,
          "lagrange_disk_keeper_file_owner" => user(),
          "lagrange_disk_keeper_start" => false,
          "lagrange_loop_scratch_accounts" => ["dev1", "dev2"]
        },
        ["disk_keeper.yml"],
        []
      )

    assert File.stat!(keeper).mode |> Bitwise.band(0o111) != 0, out
    service = File.read!(Path.join(units, "lagrange-disk-keeper.service"))

    assert service =~
             "ExecStart=#{keeper} --path / --core-days 3 --log-days 14 " <>
               "--logs /home/dev1/loops/logs --logs /home/dev2/loops/logs " <>
               "--logs /home/dev1/orch --logs /home/dev2/orch " <>
               "--logs /home/dev1/lanes --logs /home/dev2/lanes\n"

    timer = File.read!(Path.join(units, "lagrange-disk-keeper.timer"))
    assert timer =~ "OnCalendar=hourly\n"
    assert timer =~ "Persistent=true\n"

    health = File.read!(Path.join(@role, "templates/lagrange-health.service.j2"))
    assert health =~ "--disk-floor {{ lagrange_health_disk_floor }}'"
    assert File.read!(Path.join(@role, "defaults/main.yml")) =~ "lagrange_health_disk_floor: 20\n"
  end
end
