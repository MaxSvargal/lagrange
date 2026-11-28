defmodule Gatehouse.GatesOverloadQuietTest do
  @moduledoc "`testing/FR-1349`: an overload rerun held at the heavy lock says what it waits for and is stopped when it stays quiet."
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  alias Gatehouse.Gates.Overload

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    mix = Path.join(dir, "mix")
    pidfile = Path.join(dir, "child.pid")

    File.write!(mix, """
    #!/bin/sh
    echo $$ > #{pidfile}
    while true; do
      echo "heavy run: affected_platform is waiting for lock-7001"
      sleep 0.1
    done
    """)

    File.chmod!(mix, 0o755)
    shell = Mix.shell()
    Mix.shell(Mix.Shell.IO)
    Gatehouse.Config.put_override(:overload_mix, mix)
    Gatehouse.Config.put_override(:overload_quiet_ms, 2_000)

    on_exit(fn ->
      Mix.shell(shell)
      Gatehouse.Config.delete_override(:overload_mix)
      Gatehouse.Config.delete_override(:overload_quiet_ms)
    end)

    %{pidfile: pidfile}
  end

  @tag subject: "Gatehouse.Gates.Overload.local/2/quiet-rerun-is-stopped"
  test "a rerun that only waits is logged and stopped after the quiet bound",
       %{tmp_dir: dir, pidfile: pidfile} do
    out =
      capture_io(fn ->
        send(self(), {:ran, Overload.local({"affected_platform", nil}, dir)})
      end)

    assert_received {:ran, {124, output}}
    assert out =~ "waiting for lock-7001"
    assert output =~ "stopped: printed nothing but wait notes"

    pid = pidfile |> File.read!() |> String.trim()
    assert {_, status} = System.cmd("kill", ["-0", pid], stderr_to_stdout: true)
    assert status != 0
  end
end
