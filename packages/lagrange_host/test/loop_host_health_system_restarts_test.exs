defmodule LagrangeHost.LoopHostHealthSystemRestartsTest do
  # protects: deployment/FR-2629 the collector writes the system's lagrange and
  # serve units that restarted in the last 15 min, so a unit restarting on failure
  # (activating, never failed) reaches the health pass.
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @collector Path.join(LagrangeHost.package_roles(), "loop_host/files/lagrange-health-units")

  # The system lists a crash-looping serve unit and a quiet loop unit; no account is asked.
  @systemctl ~S"""
  #!/bin/sh
  echo "$*" >> "$STUB_LOG"
  case "$*" in
    *list-units*--failed*) ;;
    *list-units*) printf '%s\n' \
      "lagrange-console-serve.service loaded activating auto-restart The lagrange-console staging release" \
      "lagrange-health.service loaded inactive dead Health" ;;
  esac
  """

  # Four restarts of the serve unit, each after an exec failure; nothing for the other unit.
  @journalctl ~S"""
  #!/bin/sh
  case "$*" in
    *"-u lagrange-console-serve.service"*)
      for i in 1 2 3 4; do
        echo "lagrange-console-serve.service: Main process exited, code=exited, status=203/EXEC"
        echo "lagrange-console-serve.service: Scheduled restart job, restart counter is at $i."
      done ;;
  esac
  """

  defp stub!(dir, name, body) do
    path = Path.join(dir, name)
    File.write!(path, body)
    File.chmod!(path, 0o755)
    path
  end

  @tag scenario: "deployment/FR-2629/S1"
  test "a system serve unit restarting every 5 s is written with its count and exit status",
       %{tmp_dir: dir} do
    out = Path.join(dir, "units")

    {_, 0} =
      System.cmd(@collector, ["--probe", out],
        env: [
          {"LAGRANGE_SYSTEMCTL", stub!(dir, "systemctl", @systemctl)},
          {"LAGRANGE_JOURNALCTL", stub!(dir, "journalctl", @journalctl)},
          {"LAGRANGE_MIX_CONF", Path.join(dir, "absent.env")},
          {"LAGRANGE_PROC", Path.join(dir, "proc")},
          {"STUB_LOG", Path.join(dir, "log")}
        ],
        stderr_to_stdout: true
      )

    assert File.read!(Path.join(out, "restarts-system.txt")) ==
             "lagrange-console-serve.service 4 lagrange-console-serve.service: Main process exited, code=exited, status=203/EXEC\n"

    refute File.exists?(Path.join(out, "unread-system.txt"))

    assert File.read!(Path.join(dir, "log")) =~
             "list-units --all --plain --no-legend lagrange-*.service *-serve.service"
  end
end
