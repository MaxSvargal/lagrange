# protects: deployment/FR-2210 the egress probe asks the model API through the proxy's port and each file-provider
# member through the controller, writes one line per path and a verdict line, and fails while any path is down.
defmodule LagrangeHost.EgressProxyProbeTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @probe Path.join(LagrangeHost.package_roles(), "egress_proxy/files/lagrange-egress-probe")

  # A stub curl: through --proxy it answers STUB_CODE; on the controller socket it lists two upstreams and the exit
  # and fails the health check of each member named in STUB_DOWN.
  @curl ~S"""
  #!/bin/bash
  echo "curl $*" >> "$STUB_LOG"
  url="${*: -1}"
  case " $* " in
    *" --proxy "*) printf '%s 0.190' "$STUB_CODE"; exit 0 ;;
  esac
  case "$url" in
    */providers/proxies)
      printf '%s\n200' '{"providers":{"default":{"vehicleType":"Compatible","proxies":[{"name":"egress"}]},"upstream":{"vehicleType":"File","proxies":[{"name":"up-a"},{"name":"up-b"}]},"exit":{"vehicleType":"File","proxies":[{"name":"exit-130"}]}}}' ;;
    */healthcheck*)
      name="${url%/healthcheck*}"; name="${name##*/}"
      case " $STUB_DOWN " in
        *" $name "*) printf '%s\n503' '{"message":"An error occurred in the delay test"}' ;;
        *) printf '%s\n200' '{"delay":230}' ;;
      esac ;;
  esac
  """

  defp probe(dir, env) do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)
    File.write!(Path.join(bin, "curl"), @curl)
    File.chmod!(Path.join(bin, "curl"), 0o755)
    out = Path.join(dir, "run/status")

    {stdout, status} =
      System.cmd(
        @probe,
        ~w(--proxy http://127.0.0.1:7898 --controller #{dir}/controller.sock
           --url https://api.example/v1/messages --alive 100-402/404-599 --out #{out}),
        env:
          [
            {"PATH", bin <> ":" <> System.get_env("PATH")},
            {"STUB_LOG", Path.join(dir, "curl.log")},
            {"STUB_DOWN", ""},
            {"STUB_CODE", "401"}
          ] ++ env,
        stderr_to_stdout: true
      )

    {stdout, status, File.read!(out) |> String.split("\n", trim: true)}
  end

  @tag scenario: "deployment/FR-2210/S1"
  test "every path alive", %{tmp_dir: dir} do
    {stdout, 0, lines} = probe(dir, [])

    assert [
             "proxy ok 401 0.190s",
             "member upstream/up-a ok 230ms",
             "member upstream/up-b ok 230ms",
             "member exit/exit-130 ok 230ms",
             "egress ok " <> at
           ] = lines

    assert at =~ ~r/^\d{10}$/
    assert stdout == "egress ok #{at}\n"

    log = File.read!(Path.join(dir, "curl.log"))
    assert log =~ "--proxy http://127.0.0.1:7898 -X POST"

    assert log =~
             "/providers/proxies/upstream/up-a/healthcheck?url=https%3A%2F%2Fapi.example%2Fv1%2Fmessages"

    assert log =~ "expected=100-402%2F404-599"
    refute log =~ ~r/x-api-key|authorization/i
    assert File.stat!(Path.join(dir, "run/status")).mode |> Bitwise.band(0o777) == 0o644
  end

  @tag scenario: "deployment/FR-2210/S2"
  test "the exit down while the proxy answers is degraded", %{tmp_dir: dir} do
    {_stdout, status, lines} = probe(dir, [{"STUB_DOWN", "exit-130"}])

    assert status != 0
    assert "member exit/exit-130 down An error occurred in the delay test" in lines
    assert "proxy ok 401 0.190s" in lines
    assert List.last(lines) =~ ~r/^egress degraded \d+ exit\/exit-130$/
  end

  @tag scenario: "deployment/FR-2210/S3"
  test "a region block through the port is down", %{tmp_dir: dir} do
    {_stdout, status, lines} = probe(dir, [{"STUB_CODE", "403"}])

    assert status != 0
    assert "proxy down 403 0.190s" in lines
    assert List.last(lines) =~ ~r/^egress down \d+ proxy 403$/

    {_stdout, status, lines} = probe(dir, [{"STUB_CODE", "000"}, {"STUB_DOWN", "up-a up-b"}])
    assert status != 0
    assert List.last(lines) =~ ~r/^egress down \d+ proxy 000 upstream\/up-a upstream\/up-b$/
  end
end
