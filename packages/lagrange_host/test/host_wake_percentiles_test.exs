defmodule LagrangeHost.HostWakePercentilesTest do
  @moduledoc """
  The host status reports the wake p50 and p95 the serving release records over
  the last 7 days, asked through `host-health.sh wakes` (`sandbox/FR-333`).
  """
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @reader Path.join(LagrangeHost.package_roles(), "platform/files/lagrange-status")
  @health Path.join(LagrangeHost.priv(), "bin/host-health.sh")

  # `Lagrange.Hosting.Wakes.line/1` of the wakes of 2, 4, 6 and 30 seconds.
  @four_wakes "warn wakes: p50 4.0 s, p95 30.0 s over 4 in 7 days, over the 25 s bound"

  setup %{tmp_dir: dir} do
    bin = Path.join(dir, "bin")
    root = Path.join(dir, "opt")
    File.mkdir_p!(bin)
    File.mkdir_p!(Path.join(root, "deployed"))
    File.ln_s!("aaa111", Path.join(root, "deployed/current"))

    stub(bin, "systemctl", "exit 0")
    stub(bin, "journalctl", "exit 0")
    stub(bin, "df", ~s(printf 'h\\nx 100 40 60 40%% /\\n'))

    {:ok, bin: bin, root: root, dir: dir, health: Path.join(dir, "host-health.sh")}
  end

  defp stub(bin, name, body) do
    path = Path.join(bin, name)
    File.write!(path, "#!/bin/sh\n#{body}\n")
    File.chmod!(path, 0o755)
  end

  defp health(ctx, body), do: stub(ctx.dir, "host-health.sh", body)

  defp status(ctx) do
    System.cmd("python3", ["-I", @reader],
      env: [
        {"PATH", ctx.bin <> ":" <> System.get_env("PATH")},
        {"LAGRANGE_ROOT", ctx.root},
        {"LAGRANGE_STATE", Path.join(ctx.dir, "state")},
        {"LAGRANGE_PRODUCT", "product"},
        {"LAGRANGE_GATEWAY_UNIT", ""},
        {"LAGRANGE_HEALTH", ctx.health},
        {"LAGRANGE_STATUS_WAKES_SECONDS", "5"}
      ],
      stderr_to_stdout: true
    )
  end

  @tag scenario: "sandbox/FR-333/S2"
  test "the status shows the p50 and p95 of the recorded wakes", ctx do
    health(ctx, ~s(echo "$LAGRANGE_PRODUCT $*" > "#{ctx.dir}/asked"; echo '#{@four_wakes}'))

    {out, _status} = status(ctx)

    assert out =~ "warn wakes p50 4.0 s, p95 30.0 s over 4 in 7 days, over the 25 s bound"
    assert File.read!(Path.join(ctx.dir, "asked")) == "product wakes\n"
  end

  @tag scenario: "sandbox/FR-333/S2"
  test "wakes under the bound are ok, and a release without hosting adds no item", ctx do
    health(ctx, "echo 'ok wakes: p50 4.0 s, p95 8.0 s over 4 in 7 days, under the 25 s bound'")
    {out, _status} = status(ctx)
    assert out =~ "ok wakes p50 4.0 s, p95 8.0 s over 4 in 7 days, under the 25 s bound"

    health(ctx, "exit 0")
    {out, _status} = status(ctx)
    refute out =~ "wakes"
  end

  @tag scenario: "sandbox/FR-333/S2"
  test "a release that cannot be asked warns and fails nothing", ctx do
    health(ctx, "echo 'host-eval: no slot of product serves' >&2; exit 2")

    {out, _status} = status(ctx)

    assert out =~ "warn wakes not read: host-health.sh wakes exited 2"
    refute out =~ "fail wakes"
  end

  @tag scenario: "sandbox/FR-333/S2"
  test "the wakes question reads the summary and its line from the serving release" do
    script = File.read!(@health)
    [_, code] = Regex.run(~r/^wakes\)\n\task='(.*?)'\n\t;;/ms, script)

    assert {:ok, _quoted} = Code.string_to_quoted(code)
    assert code =~ "Lagrange.Hosting.Wakes.summary()"
    assert code =~ "Lagrange.Hosting.Wakes.line(summary)"
    assert code =~ "Lagrange.Hosting.Extension"
  end
end
