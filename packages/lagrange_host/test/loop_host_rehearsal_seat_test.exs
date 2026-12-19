# protects: the rehearsal seat's account lives on its own quota-bound XFS image and a second converge changes nothing (deployment/FR-9356/S1, S2); its slice is capped below lagrange-runs.slice and a cap at or above it is refused (deployment/FR-9357/S1, S2); its Postgres role carries the connection limit and owns its database, and its mirrors are written by it alone (deployment/FR-9358/S1); state absent removes everything and again changes nothing (deployment/FR-9359/S1)
defmodule LagrangeHost.LoopHostRehearsalSeatTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  import LagrangeHost.LoopHostCase

  @seat Path.join(LagrangeHost.package_roles(), "loop_host/files/lagrange-rehearsal-seat")

  # Every root tool the seat calls, against files under `state`: passwd, mounted, projid, limit, roles, dbs, linger.
  defp stubs(dir) do
    s = Path.join(dir, "state")
    File.mkdir_p!(Path.join(s, "linger"))
    for f <- ~w(passwd mounted roles dbs), do: File.touch!(Path.join(s, f))
    {uid, 0} = System.cmd("id", ["-u"])
    {gid, 0} = System.cmd("id", ["-g"])
    log = ~s{echo "$(basename "$0") $*" >> "#{dir}/log"\n}

    write_bins(dir, %{
      "getent" =>
        ~s{#!/bin/sh\n[ "$1" = passwd ] || exit 2\ngrep "^$2:" "#{s}/passwd" || exit 2\n},
      "useradd" => """
      #!/bin/sh
      #{log}while [ $# -gt 1 ]; do [ "$1" = -d ] && home=$2; shift; done
      echo "$1:x:#{String.trim(uid)}:#{String.trim(gid)}::$home:/bin/bash" >> "#{s}/passwd"
      mkdir -p "$home"
      """,
      "userdel" => ~s{#!/bin/sh\n#{log}sed -i "/^$1:/d" "#{s}/passwd"\n},
      "loginctl" => """
      #!/bin/sh
      #{log}case "$1" in enable-linger) touch "#{s}/linger/$2" ;; disable-linger) rm -f "#{s}/linger/$2" ;; esac
      """,
      "systemctl" => "#!/bin/sh\n#{log}",
      "truncate" => ~s{#!/bin/sh\n#{log}touch "$3"\n},
      "mkfs.xfs" => "#!/bin/sh\n#{log}",
      "mount" => ~s{#!/bin/sh\n#{log}echo "$3" >> "#{s}/mounted"\n},
      "umount" =>
        ~s{#!/bin/sh\n#{log}grep -vxF "$1" "#{s}/mounted" > "#{s}/m"; mv "#{s}/m" "#{s}/mounted"; rm -rf "$1"; mkdir "$1"\n},
      "findmnt" => ~s{#!/bin/sh\ngrep -qxF "$4" "#{s}/mounted"\n},
      "xfs_io" =>
        ~s{#!/bin/sh\n[ -f "#{s}/projid" ] && echo "projid = $(cat "#{s}/projid")"; true\n},
      "xfs_quota" => """
      #!/bin/sh
      case "$3" in
        report*) [ -f "#{s}/limit" ] && echo "##{4219} 0 0 $(cat "#{s}/limit") 00 [--------]"; exit 0 ;;
      esac
      #{log}case "$3" in
        "project -s"*) echo "${3##* }" > "#{s}/projid" ;;
        "limit -p bhard="*) g=${3#*bhard=}; echo $(( ${g%%g *} * 1048576 )) > "#{s}/limit" ;;
      esac
      """,
      "runuser" => ~s{#!/bin/sh\nwhile [ "$1" != -- ]; do shift; done\nshift\nexec "$@"\n},
      "psql" => """
      #!/bin/sh
      for a; do q=$a; done
      name=$(echo "$q" | sed -n "s/.*= '\\([^']*\\)'.*/\\1/p")
      case "$q" in
        "SELECT rolconnlimit"*) awk -v n="$name" '$1 == n { print $2 }' "#{s}/roles" ;;
        "SELECT pg_get_userbyid"*) awk -v n="$name" '$1 == n { print $2 }' "#{s}/dbs" ;;
        "SELECT 1 FROM pg_roles"*) awk -v n="$name" '$1 == n { print 1 }' "#{s}/roles" ;;
        "SELECT 1 FROM pg_database"*) awk -v n="$name" '$1 == n { print 1 }' "#{s}/dbs" ;;
        "CREATE ROLE"*) echo "$q" >> "#{dir}/log"; echo "$q" | awk '{ gsub(/"/, ""); print $3, $NF }' >> "#{s}/roles" ;;
        "CREATE DATABASE"*) echo "$q" >> "#{dir}/log"; echo "$q" | awk '{ gsub(/"/, ""); print $3, $5 }' >> "#{s}/dbs" ;;
        "DROP DATABASE"*) echo "$q" >> "#{dir}/log"; : > "#{s}/dbs" ;;
        "DROP ROLE"*) echo "$q" >> "#{dir}/log"; : > "#{s}/roles" ;;
        *) echo "unexpected: $q" >&2; exit 1 ;;
      esac
      """
    })

    s
  end

  defp vars(dir, extra) do
    Map.merge(
      %{
        "lagrange_loop_rehearsal" => "present",
        "lagrange_loop_rehearsal_user" => user(),
        "lagrange_loop_rehearsal_mount" => Path.join(dir, "srv/looprh"),
        "lagrange_loop_rehearsal_image" => Path.join(dir, "var/looprh.img"),
        "lagrange_loop_rehearsal_mirrors_dir" => Path.join(dir, "srv/git/rh"),
        "lagrange_loop_rehearsal_fstab" => Path.join(dir, "fstab"),
        "lagrange_loop_rehearsal_linger_dir" => Path.join(dir, "state/linger")
      },
      extra
    )
  end

  defp converge(dir, extra \\ %{}, args \\ []) do
    play(dir, vars(dir, extra), ["rehearsal_seat.yml"], [], ["--skip-tags", "packages"] ++ args)
  end

  # The helper alone, with the settings the task file passes it.
  defp run(dir, verb, env \\ []) do
    System.cmd(@seat, [verb],
      stderr_to_stdout: true,
      env:
        [
          {"PATH", Path.join(dir, "bin") <> ":" <> System.get_env("PATH")},
          {"LAGRANGE_RH_USER", user()},
          {"LAGRANGE_RH_IMAGE", Path.join(dir, "var/looprh.img")},
          {"LAGRANGE_RH_MOUNT", Path.join(dir, "srv/looprh")},
          {"LAGRANGE_RH_SIZE_GB", "60"},
          {"LAGRANGE_RH_MIRRORS_DIR", Path.join(dir, "srv/git/rh")},
          {"LAGRANGE_RH_MIRRORS", "lagrange rhprod"},
          {"LAGRANGE_RH_SLICE_DIR", Path.join(dir, "systemd")},
          {"LAGRANGE_RH_CPU_QUOTA", "1600%"},
          {"LAGRANGE_RH_MEMORY_MAX", "15%"},
          {"LAGRANGE_RH_FSTAB", Path.join(dir, "fstab")},
          {"LAGRANGE_RH_LINGER_DIR", Path.join(dir, "state/linger")},
          {"GIT_CONFIG_GLOBAL", "/dev/null"},
          {"GIT_CONFIG_SYSTEM", "/dev/null"}
        ] ++ env
    )
  end

  defp seat(dir) do
    stubs(dir)
    File.write!(Path.join(dir, "fstab"), "/dev/sda1 / ext4 defaults 0 1\n")
    {out, 0} = run(dir, "present")
    out
  end

  defp read(dir, rel), do: File.read!(Path.join(dir, rel))

  defp slice_conf(dir),
    do: Path.wildcard(Path.join(dir, "systemd/user-*.slice.d/10-lagrange-rehearsal.conf"))

  describe "deployment/FR-9356/S1" do
    @describetag scenario: "deployment/FR-9356/S1"

    test "the account's home is on its own XFS image with a project quota", %{tmp_dir: dir} do
      out = seat(dir)
      mnt = Path.join(dir, "srv/looprh")

      assert out =~ "changed: account #{user()}", out
      assert File.exists?(Path.join(dir, "var/looprh.img"))
      assert read(dir, "log") =~ "mkfs.xfs -q -f -L looprh #{dir}/var/looprh.img"

      assert read(dir, "fstab") ==
               "/dev/sda1 / ext4 defaults 0 1\n#{dir}/var/looprh.img #{mnt} xfs loop,nodev,nosuid,prjquota 0 0\n"

      assert read(dir, "state/mounted") == mnt <> "\n"
      assert read(dir, "state/passwd") =~ ":#{mnt}/home:/bin/bash"
      assert read(dir, "state/projid") == "4219\n"
      assert read(dir, "state/limit") == "#{58 * 1_048_576}\n"
      assert File.exists?(Path.join(dir, "state/linger/#{user()}"))
      assert File.dir?(Path.join(mnt, "home/.config/systemd/user"))
    end

    test "check mode on a bare host names the changes and makes none", %{tmp_dir: dir} do
      stubs(dir)
      File.write!(Path.join(dir, "fstab"), "")

      {out, 0} = run(dir, "present", [{"LAGRANGE_RH_DRY", "1"}])

      assert out =~ "changed: image", out
      refute File.exists?(Path.join(dir, "var/looprh.img"))
      assert read(dir, "log") == ""
      assert read(dir, "fstab") == ""
    end
  end

  describe "deployment/FR-9356/S2" do
    @describetag scenario: "deployment/FR-9356/S2"

    test "a converge right after a converge changes nothing", %{tmp_dir: dir} do
      seat(dir)
      File.write!(Path.join(dir, "log"), "")

      {out, 0} = run(dir, "present")

      assert out == "", out
      assert read(dir, "log") == ""
    end

    @tag :local_play
    test "through the role, a second converge reports no change", %{tmp_dir: dir} do
      stubs(dir)
      File.write!(Path.join(dir, "fstab"), "")
      {first, 0} = converge(dir)
      assert first =~ "changed: account #{user()}", first
      File.write!(Path.join(dir, "log"), "")

      {out, 0} = converge(dir)

      assert out =~ "changed=0", out
      assert read(dir, "log") == ""
    end
  end

  describe "deployment/FR-9357/S1" do
    @describetag scenario: "deployment/FR-9357/S1"

    test "the seat's system slice is capped in CPU and memory", %{tmp_dir: dir} do
      seat(dir)

      assert [conf] = slice_conf(dir)
      assert File.read!(conf) =~ "[Slice]\nCPUQuota=1600%\nMemoryMax=15%\n"
      assert read(dir, "log") =~ "systemctl daemon-reload"
    end
  end

  describe "deployment/FR-9357/S2" do
    @describetag scenario: "deployment/FR-9357/S2"

    @tag :local_play
    test "a memory cap at or above lagrange-runs.slice's is refused before any change", %{
      tmp_dir: dir
    } do
      stubs(dir)
      File.write!(Path.join(dir, "fstab"), "")

      {out, code} = converge(dir, %{"lagrange_loop_rehearsal_memory_max" => "45%"})

      assert code != 0
      assert out =~ "below lagrange_loop_runs_memory_max", out
      assert read(dir, "log") == ""
    end
  end

  describe "deployment/FR-9358/S1" do
    @describetag scenario: "deployment/FR-9358/S1"

    test "the Postgres role has the connection limit and owns the database; the mirrors are the seat's",
         %{tmp_dir: dir} do
      seat(dir)

      assert read(dir, "state/roles") == "#{user()} 40\n"
      assert read(dir, "state/dbs") == "lagrange_loop_rh #{user()}\n"

      for name <- ~w(lagrange rhprod) do
        mirror = Path.join(dir, "srv/git/rh/#{name}.git")
        assert File.exists?(Path.join(mirror, "HEAD"))
        assert Bitwise.band(File.stat!(mirror).mode, 0o022) == 0
      end
    end
  end

  describe "deployment/FR-9359/S1" do
    @describetag scenario: "deployment/FR-9359/S1"

    test "state absent removes the seat and a second absent changes nothing", %{tmp_dir: dir} do
      seat(dir)

      {out, 0} = run(dir, "absent")
      assert out =~ "changed: account #{user()} removed", out

      assert read(dir, "state/passwd") == ""
      assert read(dir, "state/mounted") == ""
      assert read(dir, "state/roles") == ""
      assert read(dir, "state/dbs") == ""
      assert read(dir, "fstab") == "/dev/sda1 / ext4 defaults 0 1\n"
      assert slice_conf(dir) == []
      refute File.exists?(Path.join(dir, "var/looprh.img"))
      refute File.exists?(Path.join(dir, "srv/git/rh"))
      refute File.exists?(Path.join(dir, "state/linger/#{user()}"))

      assert {"", 0} = run(dir, "absent")
    end
  end
end
