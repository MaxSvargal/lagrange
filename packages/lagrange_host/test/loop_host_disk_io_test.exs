defmodule LagrangeHost.LoopHostDiskIoTest do
  # protects: deployment/FR-9360 on a rotational root disk the loop_host role keeps the root mount's options, the
  # writeback settings, each mirror's core.fsync and the seats' build tmpfs, applies them once and a second converge
  # changes nothing; on another disk it writes none of them; on any disk a root timer sweeps /tmp/gl-* left 12 hours.
  use ExUnit.Case, async: true

  import LagrangeHost.LoopHostCase, only: [play: 4, write_bins: 2, user: 0, git: 1]

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @fstab "UUID=abc / ext4 errors=remount-ro,relatime 0 1\nUUID=def /boot ext4 defaults 0 2\n"

  @bins %{
    "findmnt" => "#!/bin/sh\necho /dev/sda1\n",
    "lsblk" => "#!/bin/sh\necho \"lsblk $*\" >> \"$STUB_LOG\"\necho \"  $STUB_ROTA\"\n",
    "sysctl" => "#!/bin/sh\necho \"sysctl $*\" >> \"$STUB_LOG\"\n",
    # A mount leaves the mounted root with the mode of its options, as the kernel does.
    "mount" => """
    #!/bin/sh
    echo "mount $*" >> "$STUB_LOG"
    for last; do :; done
    [ "$last" = / ] || { touch "$STUB_LOG.mounted"; chmod 1777 "$last"; }
    """,
    "mountpoint" => "#!/bin/sh\n[ -e \"$STUB_LOG.mounted\" ]\n",
    "systemctl" => """
    #!/bin/sh
    echo "systemctl $*" >> "$STUB_LOG"
    [ "$1" != enable ] || touch "$STUB_LOG.enabled"
    [ "$1" != is-enabled ] || [ -e "$STUB_LOG.enabled" ]
    """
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
    git(~w(init -q --bare #{Path.join(dir, "srv/git/demo.git")}))
  end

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

    assert fstab =~
             "tmpfs #{dir}/srv/lane-build tmpfs size=40%,mode=1777,nosuid,nodev,noatime 0 0\n"

    assert fsync(dir) == "committed\n"

    assert log =~ "lsblk -ndo ROTA /dev/sda1\n"
    assert log =~ "sysctl -p #{dir}/sysctl.d/60-lagrange-io.conf\n"
    assert log =~ "mount -o remount,noatime,lazytime,commit=60 /\n"
    assert log =~ "mount #{dir}/srv/lane-build\n"
    assert log =~ "systemctl enable --now lagrange-gl-sweep.timer\n"

    {out, log} = converge(dir, "1")
    assert out =~ ~r/changed=0 /, out
    refute log =~ "sysctl -p"
    refute log =~ "remount,noatime"
    assert File.read!(Path.join(dir, "fstab")) == fstab
    assert Bitwise.band(File.stat!(Path.join(dir, "srv/lane-build")).mode, 0o7777) == 0o1777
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

    [_, exec] =
      Regex.run(
        ~r/^ExecStart=(.*)$/m,
        File.read!(Path.join(dir, "units/lagrange-gl-sweep.service"))
      )

    [find | args] = exec |> String.replace("/tmp ", tmp <> " ") |> String.split(" ")
    assert {_, 0} = System.cmd(find, args)

    refute File.exists?(Path.join(tmp, "gl-old"))
    assert File.exists?(Path.join(tmp, "gl-new/_build"))
    assert File.exists?(Path.join(tmp, "loop-base-old"))
  end
end
