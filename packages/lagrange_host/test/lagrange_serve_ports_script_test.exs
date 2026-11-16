defmodule LagrangeHost.LagrangeServePortsScriptTest do
  @moduledoc "`deployment/FR-399`: `lagrange-serve-ports PORT...` refuses a port another process holds."
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @script Path.join(LagrangeHost.package_roles(), "loop_host/files/lagrange-serve-ports")

  # A fake `ss` that answers `ss -H -ltnp "sport = :PORT"` from the PORTS_FILE lines `PORT NAME`,
  # in the shape iproute2 prints: the process name sits in `users:(("NAME",pid=N,fd=N))`.
  defp run(tmp, listeners, ports) do
    bin = Path.join(tmp, "bin")
    File.mkdir_p!(bin)
    table = Path.join(tmp, "listeners")
    File.write!(table, Enum.map_join(listeners, "", fn {port, name} -> "#{port} #{name}\n" end))

    File.write!(Path.join(bin, "ss"), """
    #!/usr/bin/env bash
    [ "$1 $2" = "-H -ltnp" ] || { echo "unexpected ss arguments: $*" >&2; exit 2; }
    port="${3##*:}"
    while read -r p name; do
      [ "$p" = "$port" ] && printf 'LISTEN 0 4096 *:%s *:* users:(("%s",pid=812,fd=7))\\n' "$p" "$name"
    done < "$LISTENERS"
    exit 0
    """)

    File.chmod!(Path.join(bin, "ss"), 0o755)

    System.cmd(@script, ports,
      env: [{"PATH", bin <> ":" <> System.get_env("PATH")}, {"LISTENERS", table}],
      stderr_to_stdout: true
    )
  end

  describe "deployment/FR-399/S1" do
    @describetag scenario: "deployment/FR-399/S1"
    @describetag subject: "deployment/FR-399/S1"

    test "a port held by another process names the holder", %{tmp_dir: tmp} do
      {out, status} = run(tmp, [{443, "xray"}], ["443", "80"])
      assert status == 1
      assert out =~ "443" and out =~ "xray", out
      assert out =~ "lagrange_serve_caddy_global.https_port"
    end

    test "the first holder that is not caddy refuses, whatever the other ports hold",
         %{tmp_dir: tmp} do
      {out, status} = run(tmp, [{8443, "caddy"}, {80, "nginx"}], ["8443", "80"])
      assert status == 1
      assert out =~ "80" and out =~ "nginx", out
      refute out =~ "8443"
    end
  end

  describe "deployment/FR-399/S2" do
    @describetag scenario: "deployment/FR-399/S2"
    @describetag subject: "deployment/FR-399/S2"

    test "free ports and ports caddy holds pass in silence", %{tmp_dir: tmp} do
      assert {"", 0} = run(tmp, [{8443, "caddy"}], ["8443", "80"])
    end

    test "a bad port is a usage error", %{tmp_dir: tmp} do
      assert {_out, 2} = run(tmp, [], ["http"])
      assert {_out, 2} = run(tmp, [], [])
    end
  end
end
