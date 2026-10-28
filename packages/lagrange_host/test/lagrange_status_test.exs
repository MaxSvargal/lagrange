defmodule LagrangeHost.LagrangeStatusTest do
  use ExUnit.Case, async: true

  @moduletag :tmp_dir

  @script Path.join(LagrangeHost.package_roles(), "platform/files/lagrange-status")

  setup %{tmp_dir: dir} do
    bin = Path.join(dir, "bin")
    root = Path.join(dir, "opt")
    state = Path.join(dir, "state")
    File.mkdir_p!(bin)
    File.mkdir_p!(Path.join(root, "deployed"))
    File.mkdir_p!(state)
    File.ln_s!("aaa111", Path.join(root, "deployed/current"))
    File.ln_s!("bbb222", Path.join(root, "deployed/previous"))
    now = DateTime.utc_now() |> DateTime.truncate(:second) |> DateTime.to_iso8601()

    File.write!(
      Path.join(state, "drift.json"),
      ~s({"checked_at": "#{now}", "changed": 0, "failed": 0})
    )

    stub(bin, "systemctl", "exit 0")

    stub(
      bin,
      "df",
      ~s(printf 'Filesystem 1K-blocks Used Available Capacity Mounted\\nx 100 40 60 40%% /\\n')
    )

    ok = "signal=backup-tenants state=ok"
    stub(bin, "journalctl", "printf '%s\\n' '#{ok}'")

    {:ok, bin: bin, root: root, state: state, dir: dir}
  end

  defp stub(bin, name, body) do
    path = Path.join(bin, name)
    File.write!(path, "#!/bin/sh\n#{body}\n")
    File.chmod!(path, 0o755)
  end

  defp status(ctx) do
    System.cmd("python3", ["-I", @script],
      env: [
        {"PATH", ctx.bin <> ":" <> System.get_env("PATH")},
        {"AXONN_ROOT", ctx.root},
        {"AXONN_STATE", ctx.state}
      ],
      stderr_to_stdout: true
    )
  end

  describe "deployment/FR-080: lagrange-status reads the host in one call" do
    test "S1: a healthy host prints each item and exits 0", ctx do
      assert {out, 0} = status(ctx)
      assert out =~ "ok release serving=aaa111 previous=bbb222"
      assert out =~ "ok units none failed"
      assert out =~ "ok backup:backup-tenants"
      assert out =~ "ok drift"
      assert out =~ "ok volume:root 60% free"
    end

    test "S2: a failing backup signal is named with its detail, the last one deciding", ctx do
      lines = [
        "signal=restore-drill state=fail detail=old failure",
        "signal=restore-drill state=ok",
        "signal=files-snapshot state=ok",
        "signal=files-snapshot state=fail detail=restic repository locked"
      ]

      stub(ctx.bin, "journalctl", "printf '%s\\n' '#{Enum.join(lines, "' '")}'")

      assert {out, 1} = status(ctx)
      assert out =~ "fail backup:files-snapshot restic repository locked"
      assert out =~ "ok backup:restore-drill"
    end

    test "a stale drift summary, a failed unit and a full volume each fail", ctx do
      File.write!(
        Path.join(ctx.state, "drift.json"),
        ~s({"checked_at": "2020-01-01T00:00:00+00:00", "changed": 0, "failed": 0})
      )

      stub(ctx.bin, "systemctl", "echo axonn-drift.service loaded failed failed Drift")
      stub(ctx.bin, "df", ~s(printf 'h\\nx 100 95 5 95%% /\\n'))

      assert {out, 1} = status(ctx)
      assert out =~ "fail drift summary is"
      assert out =~ "fail units failed: axonn-drift.service"
      assert out =~ "fail volume:root 5% free"
    end

    test "the remote command is quoted word by word" do
      assert {"ssh", ["max@h", "sudo /usr/local/bin/lagrange-status 'a b' 'it'\\''s'"]} =
               LagrangeHost.Remote.ssh("max@h", [
                 "sudo",
                 "/usr/local/bin/lagrange-status",
                 "a b",
                 "it's"
               ])
    end

    test "S3: the reader names no file under /etc/axonn" do
      refute File.read!(@script) =~ "/etc/axonn"
    end
  end
end
