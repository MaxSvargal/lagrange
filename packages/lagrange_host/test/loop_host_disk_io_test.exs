defmodule LagrangeHost.LoopHostDiskIoTest do
  # protects: deployment/FR-9360 on a rotational root disk the loop_host role keeps the root mount's options, the
  # writeback settings, each mirror's core.fsync and zswap, applies them once and a second converge changes nothing, and
  # takes away the build tmpfs of an earlier role once no live seat builds in it; on another disk it writes none of
  # them; on any disk a root timer sweeps /tmp/gl-* left 12 hours.
  use ExUnit.Case, async: true

  import LagrangeHost.LoopHostCase, only: [play: 4, write_bins: 2, user: 0, group: 0, git: 1]

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @fstab "UUID=abc / ext4 errors=remount-ro,relatime 0 1\nUUID=def /boot ext4 defaults 0 2\n"

  @bins %{
    "findmnt" => "#!/bin/sh\necho /dev/sda1\n",
    "lsblk" => "#!/bin/sh\necho \"lsblk $*\" >> \"$STUB_LOG\"\necho \"  $STUB_ROTA\"\n",
    "sysctl" => "#!/bin/sh\necho \"sysctl $*\" >> \"$STUB_LOG\"\n",
    "mount" => "#!/bin/sh\necho \"mount $*\" >> \"$STUB_LOG\"\n",
    "mountpoint" => "#!/bin/sh\n[ -e \"$2/.mounted\" ]\n",
    "umount" => "#!/bin/sh\necho \"umount $*\" >> \"$STUB_LOG\"\nrm \"$1/.mounted\"\n",
    "systemd-tmpfiles" => "#!/bin/sh\necho \"systemd-tmpfiles $*\" >> \"$STUB_LOG\"\n",
    "systemctl" =>
      "#!/bin/sh\necho \"systemctl $*\" >> \"$STUB_LOG\"\non=\"$(dirname \"$0\")/enabled\"\n" <>
        "case \"$1\" in enable) touch \"$on\" ;; is-enabled) [ -e \"$on\" ] ;; esac\n"
  }

  defp converge(dir, rota) do
    write_bins(dir, @bins)
    log = Path.join(dir, "log")
    File.write!(log, "")

    vars = %{
      "lagrange_io_fstab" => Path.join(dir, "fstab"),
      "lagrange_io_sysctl" => Path.join(dir, "sysctl.d/60-lagrange-io.conf"),
      "lagrange_io_bfq_file_owner" => user(),
      "lagrange_loop_mirror_root" => Path.join(dir, "srv/git"),
      "lagrange_loop_repos" => [%{"name" => "demo"}],
      "lagrange_lane_build_tmpfs" => Path.join(dir, "srv/lane-build"),
      "lagrange_product" => "lagrange-loop",
      "lagrange_zswap_tmpfiles" => zswap(dir),
      "lagrange_zswap_owner" => user(),
      "lagrange_zswap_group" => group(),
      "lagrange_gl_sweep_units" => Path.join(dir, "units")
    }

    {out, status} = play(dir, vars, ["disk_io.yml"], [{"STUB_LOG", log}, {"STUB_ROTA", rota}])
    assert status == 0, out
    {out, File.read!(log)}
  end

  defp setup_host(dir) do
    File.write!(Path.join(dir, "fstab"), @fstab)
    File.mkdir_p!(Path.join(dir, "sysctl.d"))
    File.mkdir_p!(Path.join(dir, "units"))
    File.mkdir_p!(Path.join(dir, "tmpfiles.d"))
    git(~w(init -q --bare #{Path.join(dir, "srv/git/demo.git")}))
  end

  defp zswap(dir), do: Path.join(dir, "tmpfiles.d/lagrange-loop-zswap.conf")

  defp fsync(dir),
    do: System.cmd("git", ~w(config --file #{dir}/srv/git/demo.git/config core.fsync)) |> elem(0)

  @tag scenario: "deployment/FR-9360/S1"
  @tag :local_play
  @tag timeout: 300_000
  test "a rotational root disk takes the settings once, and a second converge changes nothing", %{
    tmp_dir: dir
  } do
    setup_host(dir)
    {_, log} = converge(dir, "1")

    assert File.read!(Path.join(dir, "sysctl.d/60-lagrange-io.conf")) =~
             "vm.dirty_background_ratio = 10\nvm.dirty_expire_centisecs = 12000\n" <>
               "vm.dirty_ratio = 40\nvm.dirty_writeback_centisecs = 1500\n"

    fstab = File.read!(Path.join(dir, "fstab"))
    assert fstab =~ "UUID=abc / ext4 errors=remount-ro,noatime,lazytime,commit=60 0 1\n"
    assert fstab =~ "UUID=def /boot ext4 defaults 0 2\n"

    assert fsync(dir) == "committed\n"
    assert File.read!(zswap(dir)) =~ "/sys/module/zswap/parameters/enabled - - - - Y\n"

    assert log =~ "lsblk -ndo ROTA /dev/sda1\n"
    assert log =~ "sysctl -p #{dir}/sysctl.d/60-lagrange-io.conf\n"
    assert log =~ "mount -o remount,noatime,lazytime,commit=60 /\n"
    assert log =~ "systemd-tmpfiles --create #{zswap(dir)}\n"
    assert log =~ "systemctl enable --now lagrange-gl-sweep.timer\n"

    {out, log} = converge(dir, "1")
    assert out =~ ~r/changed=0 /, out
    refute log =~ "sysctl -p"
    refute log =~ "remount,noatime"
    refute log =~ "systemd-tmpfiles"
    assert File.read!(Path.join(dir, "fstab")) == fstab
  end

  @tag :local_play
  @tag timeout: 300_000
  test "the build tmpfs of an earlier role goes, and waits for the seat that still builds in it",
       %{tmp_dir: dir} do
    setup_host(dir)
    build = Path.join(dir, "srv/lane-build")
    lock = Path.join(dir, "seat.lock")
    for made <- [Path.join(build, "gate-demo-1"), lock], do: File.mkdir_p!(made)
    File.write!(Path.join(build, ".mounted"), "")
    File.write!(Path.join(build, "gate-demo-1/.holder"), lock <> "\n")
    File.write!(Path.join(lock, "pid"), System.pid() <> "\n")
    File.write!(Path.join(dir, "fstab"), @fstab <> "tmpfs #{build} tmpfs size=40% 0 0\n")

    {_, log} = converge(dir, "1")
    refute File.read!(Path.join(dir, "fstab")) =~ "tmpfs"
    refute log =~ "umount"

    File.rm_rf!(lock)
    {_, log} = converge(dir, "1")
    assert log =~ "umount #{build}\n"
  end

  @tag scenario: "deployment/FR-9360/S2"
  @tag :local_play
  @tag timeout: 300_000
  test "another disk takes none of them, and the sweep still runs", %{tmp_dir: dir} do
    setup_host(dir)
    {_, log} = converge(dir, "0")

    refute File.exists?(Path.join(dir, "sysctl.d/60-lagrange-io.conf"))
    assert File.read!(Path.join(dir, "fstab")) == @fstab
    assert fsync(dir) == ""
    refute File.exists?(zswap(dir))
    refute log =~ "mount"
    assert log =~ "systemctl enable --now lagrange-gl-sweep.timer\n"
  end

  @tag scenario: "deployment/FR-9360/S3"
  @tag :local_play
  @tag timeout: 300_000
  test "the sweep removes a run directory left 12 hours and keeps a newer one and other entries",
       %{
         tmp_dir: dir
       } do
    setup_host(dir)
    {_, _} = converge(dir, "0")
    tmp = Path.join(dir, "tmp")

    for name <- ~w(gl-old gl-new loop-base-old) do
      File.mkdir_p!(Path.join([tmp, name, "_build"]))
    end

    for name <- ~w(gl-old loop-base-old),
        do: File.touch!(Path.join(tmp, name), System.os_time(:second) - 13 * 3600)

    # A run directory that goes away during the sweep makes find exit 1; the stub does that on the removing call.
    bin = Path.join(dir, "race")
    File.mkdir_p!(bin)

    File.write!(Path.join(bin, "find"), """
    #!/bin/sh
    /usr/bin/find "$@"
    case "$*" in *-exec*) exit 1 ;; esac
    """)

    File.chmod!(Path.join(bin, "find"), 0o755)
    assert {"", 0} = sweep(dir, tmp, bin)

    refute File.exists?(Path.join(tmp, "gl-old"))
    assert File.exists?(Path.join(tmp, "gl-new/_build"))
    assert File.exists?(Path.join(tmp, "loop-base-old"))

    # A stale directory the sweep cannot remove fails the unit and is named.
    stuck = Path.join(tmp, "gl-stuck")
    File.mkdir_p!(stuck)
    File.touch!(stuck, System.os_time(:second) - 13 * 3600)
    File.write!(Path.join(bin, "rm"), "#!/bin/sh\nexit 1\n")
    File.chmod!(Path.join(bin, "rm"), 0o755)
    assert {left, 1} = sweep(dir, tmp, bin)
    assert left =~ "gl-stuck"
  end

  # Runs the installed unit's own command over the fixture's temp directory.
  defp sweep(dir, tmp, bin) do
    unit = File.read!(Path.join(dir, "units/lagrange-gl-sweep.service"))
    [_, script] = Regex.run(~r/^ExecStart=\/bin\/sh -c '(.*)'$/m, unit)

    System.cmd("/bin/sh", ["-c", String.replace(script, "find /tmp ", "find #{tmp} ")],
      env: [{"PATH", bin <> ":" <> System.get_env("PATH")}]
    )
  end
end
