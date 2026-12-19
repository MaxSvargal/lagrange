defmodule LagrangeHost.LoopHostLogindSessionsTest do
  # protects: the session sweep terminates each closing session
  # whose leader is gone and keeps the others, restarts logind and fails over the
  # limit, and the loop_host role installs it with its timer and the loop accounts'
  # runtime dir fallback.
  use ExUnit.Case, async: true

  import LagrangeHost.LoopHostCase, only: [play: 4, user: 0]

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @role Path.join(LagrangeHost.package_roles(), "loop_host")
  @sweep Path.join(@role, "files/lagrange-sessions")

  # Sessions 1 and 2 are closing, 1 with its leader gone; 3 is active with its leader
  # gone; after a restart the list holds STUB_AFTER rows.
  @loginctl ~S"""
  #!/bin/sh
  echo "loginctl $*" >> "$STUB_LOG"
  case "$1" in
    list-sessions)
      if [ -e "$STUB_DIR/restarted" ]; then
        i=0; while [ "$i" -lt "$STUB_AFTER" ]; do echo "$i 1000 gate - - active no -"; i=$((i + 1)); done
      else
        printf '1 1000 gate - - closing no -\n2 1000 gate - - closing no -\n3 1000 gate - - active no -\n'
      fi ;;
    show-session) case "$2" in 1) echo 901 ;; 2) echo 902 ;; *) echo 903 ;; esac ;;
  esac
  """

  @systemctl ~S"""
  #!/bin/sh
  echo "systemctl $*" >> "$STUB_LOG"
  touch "$STUB_DIR/restarted"
  """

  defp sweep(dir, limit, rows) do
    for {name, body} <- [{"loginctl", @loginctl}, {"systemctl", @systemctl}] do
      File.write!(Path.join(dir, name), body)
      File.chmod!(Path.join(dir, name), 0o755)
    end

    File.mkdir_p!(Path.join(dir, "proc/902"))

    {out, status} =
      System.cmd(@sweep, ["--limit", "#{limit}"],
        env: [
          {"LAGRANGE_LOGINCTL", Path.join(dir, "loginctl")},
          {"LAGRANGE_SYSTEMCTL", Path.join(dir, "systemctl")},
          {"LAGRANGE_PROC", Path.join(dir, "proc")},
          {"STUB_DIR", dir},
          {"STUB_AFTER", "#{rows}"},
          {"STUB_LOG", Path.join(dir, "log")}
        ],
        stderr_to_stdout: true
      )

    {status, out, File.read!(Path.join(dir, "log"))}
  end

  test "a closing session with its leader gone is terminated, the others are kept", %{
    tmp_dir: dir
  } do
    {0, out, log} = sweep(dir, 1000, 0)

    assert log =~ "loginctl terminate-session 1\n"
    refute log =~ "terminate-session 2"
    refute log =~ "terminate-session 3"
    refute log =~ "systemctl"
    assert out =~ "released 1 closing sessions"
  end

  test "over the limit logind is restarted, and a count still over it fails the unit", %{
    tmp_dir: dir
  } do
    {0, _, log} = sweep(dir, 2, 2)
    assert log =~ "systemctl restart systemd-logind\n"

    File.rm!(Path.join(dir, "restarted"))
    File.rm!(Path.join(dir, "log"))
    {1, out, _} = sweep(dir, 2, 5)
    assert out =~ "<3>lagrange-sessions: 5 sessions, over the limit of 2\n"
  end

  @tag :local_play
  @tag timeout: 300_000
  test "the role installs the sweep, its timer and the runtime dir fallback", %{tmp_dir: dir} do
    sweep = Path.join(dir, "bin/lagrange-sessions")
    File.mkdir_p!(Path.dirname(sweep))
    units = Path.join(dir, "units")
    home = Path.join(dir, "home/dev1")
    File.mkdir_p!(units)
    File.mkdir_p!(home)
    File.write!(Path.join(home, ".bashrc"), "# skel\n")

    vars = %{
      "lagrange_sessions" => sweep,
      "lagrange_sessions_units" => units,
      "lagrange_sessions_file_owner" => user(),
      "lagrange_sessions_start" => false,
      "lagrange_sessions_homes" => [home]
    }

    {out, 0} = play(dir, vars, ["logind_sessions.yml"], [])
    {again, 0} = play(dir, vars, ["logind_sessions.yml"], [])
    assert again =~ ~r/changed=0/, again

    assert File.stat!(sweep).mode |> Bitwise.band(0o111) != 0, out
    service = File.read!(Path.join(units, "lagrange-sessions.service"))
    assert service =~ "ExecStart=#{sweep} --limit 1000\n"
    assert File.read!(Path.join(units, "lagrange-sessions.timer")) =~ "OnCalendar=*:0/10\n"

    bashrc = File.read!(Path.join(home, ".bashrc"))
    assert bashrc =~ ~r/\A# BEGIN lagrange runtime dir\n/
    assert bashrc =~ ~s|export XDG_RUNTIME_DIR="/run/user/$(id -u)"|
    assert bashrc =~ "# skel\n"

    assert bashrc =~ ~s(export DBUS_SESSION_BUS_ADDRESS="unix:path=$XDG_RUNTIME_DIR/bus")
  end
end
