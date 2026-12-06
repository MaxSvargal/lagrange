defmodule Gatehouse.RemoteStreamHangTest do
  @moduledoc "`testing/FR-1398`: a remote seat's stream that goes quiet is ended at the quiet bound."
  use ExUnit.Case, async: true

  alias Gatehouse.{Config, HeavyRun.Remote}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)
    File.write!(Path.join(dir, ".gatehouse.exs"), "[heavy_run: [hang_minutes: 0.025]]\n")

    Config.put_scoped(:root, dir)
    Config.put_scoped(:env, %{"PATH" => bin <> ":" <> System.get_env("PATH", "")})
    %{bin: bin}
  end

  @tag scenario: "testing/FR-1398/S2"
  test "a seat whose gate prints its seat line and then nothing ends with the hung line",
       %{tmp_dir: dir, bin: bin} do
    pidfile = Path.join(dir, "ssh.pid")
    ssh = Path.join(bin, "ssh")

    File.write!(ssh, """
    #!/bin/sh
    echo "lane-gate: seat free"
    sleep 600 &
    echo $! > #{pidfile}
    wait
    """)

    File.chmod!(ssh, 0o755)
    seat = %{name: "dev1", host: "dev1", repo: "/srv/repo", remote: "dev1:/srv/repo"}

    {micros, answer} = :timer.tc(fn -> Remote.heavy(seat, ["heavy", "enqueue"]) end)

    assert {:ok, 124, out} = answer
    assert out =~ "lane-gate: seat free"

    assert out =~
             ~r/hung: printed nothing and used no CPU for [\d.]+ minutes: ssh dev1 lagrange-lane-gate heavy/

    assert micros < 13_000_000

    pid = pidfile |> File.read!() |> String.trim()
    assert {_, status} = System.cmd("kill", ["-0", pid], stderr_to_stdout: true)
    assert status != 0
  end
end
