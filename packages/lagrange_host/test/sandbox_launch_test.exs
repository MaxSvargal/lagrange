defmodule LagrangeHost.SandboxLaunchTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @script Path.join(LagrangeHost.package_roles(), "platform/files/product-sandbox-launch")
  @status Path.join(LagrangeHost.package_roles(), "platform/files/lagrange-status")

  setup %{tmp_dir: dir} do
    bin = Path.join(dir, "bin")
    root = Path.join(dir, "opt")
    File.mkdir_p!(bin)
    File.mkdir_p!(Path.join(root, "deployed"))
    File.ln_s!("aaa111", Path.join(root, "deployed/current"))
    File.ln_s!("aaa111", Path.join(root, "deployed/slot-a"))
    File.ln_s!("bbb222", Path.join(root, "deployed/slot-b"))

    {:ok, bin: bin, root: root, log: Path.join(dir, "probes.log"), dir: dir}
  end

  defp stub(bin, name, body) do
    path = Path.join(bin, name)
    File.write!(path, "#!/bin/sh\n#{body}\n")
    File.chmod!(path, 0o755)
  end

  defp env(ctx, extra) do
    [
      {"PATH", ctx.bin <> ":" <> System.get_env("PATH")},
      {"LAGRANGE_ROOT", ctx.root},
      {"LAGRANGE_PROBES_LOG", ctx.log},
      {"LAGRANGE_STATE", ctx.dir},
      {"LAGRANGE_PRODUCT", "product"}
    ] ++ extra
  end

  defp launch(ctx, args, extra \\ []) do
    System.cmd("python3", ["-I", @script | args], env: env(ctx, extra), stderr_to_stdout: true)
  end

  defp state(ctx, lines) do
    File.write!(ctx.log, Enum.join(lines, "\n") <> "\n")
    {out, 0} = launch(ctx, ["state"])
    String.trim(out)
  end

  describe "deployment/FR-087: the record and the state read from it" do
    test "a probe run is appended with the slot's commit and outcome", ctx do
      assert {_, 0} = launch(ctx, ["record", "b"], [{"SERVICE_RESULT", "exit-code"}])
      assert {_, 0} = launch(ctx, ["record", "a"], [{"SERVICE_RESULT", "success"}])

      assert [first, second] = ctx.log |> File.read!() |> String.split("\n", trim: true)
      assert first =~ ~r/^20\S+ bbb222 b fail exit-code$/
      assert second =~ ~r/^20\S+ aaa111 a ok success$/
    end

    test "S1: no pass ever recorded is never", ctx do
      assert state(ctx, ["2026-10-27T08:00:00Z aaa111 a fail exit-code"]) == "never"
    end

    test "S2: a serving release that fails after another passed is stopped, naming it", ctx do
      lines = [
        "2026-10-20T08:00:00Z old000 b ok success",
        "2026-10-27T08:00:00Z aaa111 a fail exit-code"
      ]

      assert state(ctx, lines) == "stopped old000 2026-10-20T08:00:00Z"
    end

    test "S3: a passing probe of the serving release is ok", ctx do
      lines = [
        "2026-10-27T08:00:00Z aaa111 a fail exit-code",
        "2026-10-27T09:00:00Z aaa111 a ok success"
      ]

      assert state(ctx, lines) == "ok"
    end

    test "a release with no record is unknown, and so is a host with no log", ctx do
      assert state(ctx, ["2026-10-27T08:00:00Z zzz999 a ok success"]) == "unknown"
      File.rm!(ctx.log)
      assert {"unknown\n", 0} = launch(ctx, ["state"])
    end

    test "a refused candidate's failures leave the serving release ok", ctx do
      lines = [
        "2026-10-27T08:00:00Z aaa111 a ok success",
        "2026-10-27T09:00:00Z bbb222 b fail exit-code",
        "2026-10-27T09:01:00Z bbb222 b fail exit-code"
      ]

      assert state(ctx, lines) == "ok"
    end

    test "probe starts the unit of the slot that serves the current release", ctx do
      calls = Path.join(ctx.dir, "calls")

      stub(ctx.bin, "systemctl", """
      echo "$@" >>#{calls}
      case "$1 $3" in "is-active product@a.service") exit 0 ;; "is-active product@b.service") exit 3 ;; esac
      """)

      assert {_, 0} = launch(ctx, ["probe"])
      assert File.read!(calls) =~ "start product-probe@a.service"
      refute File.read!(calls) =~ "product-probe@b"
    end
  end

  describe "deployment/FR-080 and FR-087: status reports the launch state" do
    defp status(ctx, state) do
      stub(ctx.bin, "product-sandbox-launch", "echo '#{state}'")

      stub(ctx.bin, "systemctl", """
      test "$1" = show && printf 'LoadState=loaded\\nActiveState=active\\nSubState=running\\n'
      exit 0
      """)

      stub(ctx.bin, "journalctl", "echo 'signal=x state=ok'")
      stub(ctx.bin, "df", ~s(printf 'h\\nx 100 40 60 40%% /\\n'))
      now = DateTime.utc_now() |> DateTime.to_iso8601()

      File.write!(
        Path.join(ctx.dir, "drift.json"),
        ~s({"checked_at": "#{now}", "changed": 0, "failed": 0})
      )

      System.cmd("python3", ["-I", @status],
        env: env(ctx, [{"LAGRANGE_GATEWAY_UNIT", "gateway.service"}]),
        stderr_to_stdout: true
      )
    end

    test "never and stopped fail, unknown warns, ok passes", ctx do
      assert {out, 1} = status(ctx, "never")
      assert out =~ "fail sandbox-launch never"

      assert {out, 1} = status(ctx, "stopped old000 2026-10-20T08:00:00Z")
      assert out =~ "fail sandbox-launch stopped old000 2026-10-20T08:00:00Z"

      assert {out, 0} = status(ctx, "unknown")
      assert out =~ "warn sandbox-launch unknown"

      assert {out, 0} = status(ctx, "ok")
      assert out =~ "ok sandbox-launch"
    end
  end
end
