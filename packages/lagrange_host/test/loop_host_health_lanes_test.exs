defmodule LagrangeHost.LoopHostHealthLanesTest do
  # protects: deployment/FR-12293 the health probe lists each lane of an account whose unit failed in the last six hours
  # and does not run, with the time and systemd's line, and the steward gets the directory of the list
  use ExUnit.Case, async: true

  import LagrangeHost.LoopHostCase, only: [write_bins: 2]

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @role Path.join(LagrangeHost.package_roles(), "loop_host")
  @collector Path.join(@role, "files/lagrange-health-units")

  @bins %{
    "systemctl" => ~S"""
    #!/bin/sh
    case "$*" in *"--user list-units"*"lane-*.service"*) echo "lane-two.service loaded active running lane two" ;; esac
    """,
    "journalctl" => ~S"""
    #!/bin/sh
    case "$*" in *"--since=-6h"*"_UID=1001 _COMM=systemd"*) cat "$STUB_DIR/journal" ;; esac
    """,
    "id" => "#!/bin/sh\necho 1001\n",
    "setpriv" => "#!/bin/sh\nshift 3\nexec \"$@\"\n"
  }

  @journal """
  1798600000.100000 ci systemd[812]: lane-one.service: Failed with result 'exit-code'.
  1798603822.118211 ci systemd[812]: lane-one.service: Main process exited, code=killed, status=9/KILL
  1798603822.118300 ci systemd[812]: lane-one.service: Failed with result 'oom-kill'.
  1798603822.118400 ci systemd[812]: lane-one.service: Consumed 5min 1.2s CPU time.
  1798603822.218300 ci systemd[812]: lane-two.service: Failed with result 'oom-kill'.
  1798603823.118300 ci systemd[812]: lagrange-loop-abc.service: Failed with result 'oom-kill'.
  """

  @tag scenario: "deployment/FR-12293/S1"
  test "S1 a killed lane is listed with the time of its last failure, a running one is not",
       %{tmp_dir: dir} do
    bin = write_bins(dir, @bins)
    File.write!(Path.join(dir, "journal"), @journal)
    out = Path.join(dir, "units")

    {_, 0} =
      System.cmd(@collector, ["--probe", out, "dev1"],
        env: [
          {"LAGRANGE_SYSTEMCTL", Path.join(bin, "systemctl")},
          {"LAGRANGE_JOURNALCTL", Path.join(bin, "journalctl")},
          {"LAGRANGE_ID", Path.join(bin, "id")},
          {"LAGRANGE_SETPRIV", Path.join(bin, "setpriv")},
          {"LAGRANGE_MIX_CONF", Path.join(dir, "absent.env")},
          {"STUB_DIR", dir}
        ],
        stderr_to_stdout: true
      )

    assert File.read!(Path.join(out, "lanes-dev1.txt")) ==
             "lane-one.service 1798603822 Failed with result 'oom-kill'.\n"
  end

  @tag scenario: "deployment/FR-12293/S1"
  test "S1 the steward's pass reads the directory the probe writes" do
    steward = File.read!(Path.join(@role, "templates/lagrange-steward.service.j2"))
    assert steward =~ ~r/^ExecStart=.* steward .*--units \{\{ lagrange_health_units_dir \}\}$/m
  end
end
