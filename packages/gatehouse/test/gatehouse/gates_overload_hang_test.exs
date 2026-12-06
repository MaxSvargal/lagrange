defmodule Gatehouse.GatesOverloadHangTest do
  @moduledoc "`testing/FR-1398`: an overload rerun whose child exited while a process it started holds the output is ended at the quiet bound."
  use ExUnit.Case, async: true

  alias Gatehouse.Gates.Overload

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @tag scenario: "testing/FR-1398/S1"
  test "a local rerun that leaves an idle grandchild fails with the hung line",
       %{tmp_dir: dir} do
    mix = Path.join(dir, "mix")
    pidfile = Path.join(dir, "grandchild.pid")

    File.write!(mix, """
    #!/bin/sh
    echo "rerun output"
    sleep 600 &
    echo $! > #{pidfile}
    wait
    """)

    File.chmod!(mix, 0o755)

    {micros, {status, output}} =
      :timer.tc(fn ->
        Overload.local({"affected_platform", nil}, dir, mix: mix, hang_ms: 1_500)
      end)

    assert status == 124
    assert output =~ "rerun output"

    assert output =~
             ~r/hung: printed nothing and used no CPU for [\d.]+ minutes: .*mix gatehouse\.step affected_platform --all in /

    assert micros < 13_000_000

    pid = pidfile |> File.read!() |> String.trim()
    assert {_, status} = System.cmd("kill", ["-0", pid], stderr_to_stdout: true)
    assert status != 0
  end
end
