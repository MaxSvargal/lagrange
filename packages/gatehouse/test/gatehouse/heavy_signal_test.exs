defmodule Gatehouse.HeavySignalTest do
  # Sync: each test holds loopback ports it found by closing probes.
  use ExUnit.Case, async: false

  # protects: testing/FR-1355, a queue run that gets a signal ends red with 128 plus the signal and names its sender's pid, command line and directory, and a BEAM that shut down on TERM with exit 0 ends 143

  import Gatehouse.HeavyQueueFixture

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 180_000

  describe "testing/FR-1355/S1" do
    @describetag scenario: "testing/FR-1355/S1"

    test "a kill by the command's pattern names the sender in wait and in the log", %{
      tmp_dir: dir
    } do
      context = queue(dir)
      a = enqueue(context, "A")
      assert_started("A")

      # As `pkill -f` does, by a pattern only A's command line holds; the
      # sender is the shell itself (`kill` is its builtin), which stays.
      {sender, pid, cwd} =
        sender(dir, ~s{kill -TERM $(pgrep -f "$PATTERN")}, [{"PATTERN", "pid-A; echo A-out"}])

      assert {out, 143} = heavy(context, ["wait", a])
      ending = out |> String.split("\n") |> Enum.find(&(&1 =~ "heavy run #{a}:"))
      assert ending =~ "SIGTERM"
      assert ending =~ "pid #{pid}"
      assert ending =~ "kill -TERM"
      assert ending =~ cwd

      log = File.read!(Path.join(context.queue, "#{a}.log"))
      assert log =~ "SIGTERM"
      assert log =~ "pid #{pid}"
      assert log =~ cwd
      assert ticket(context, a)["ended_by"] == "signal"
      Port.close(sender)
    end
  end

  describe "testing/FR-1355/S2" do
    @describetag scenario: "testing/FR-1355/S2"

    test "a command that exits 0 on TERM sent to its guard alone ends 143", %{tmp_dir: dir} do
      context = queue(dir)

      a =
        enqueue_script(context, """
        echo $$ > pid-A; exec 3<>/dev/tcp/127.0.0.1/#{context.signal}; echo A >&3
        trap 'echo A-got-term; exit 0' TERM
        sleep 60 & wait $!
        """)

      assert_started("A")
      {guard, 0} = System.cmd("ps", ["-o", "ppid=", "-p", command_pid(context, "A")])

      {sender, pid, _cwd} =
        sender(dir, ~s{kill -TERM "$GUARD"}, [{"GUARD", String.trim(guard)}])

      assert {out, 143} = heavy(context, ["wait", a])
      assert out =~ "A-got-term"
      assert out =~ "SIGTERM from pid #{pid}"
      Port.close(sender)
    end
  end

  describe "testing/FR-1355/S3" do
    @describetag scenario: "testing/FR-1355/S3"

    test "a command that printed the BEAM's SIGTERM notice and exited 0 ends 143", %{
      tmp_dir: dir
    } do
      context = queue(dir)

      a =
        enqueue_script(context, """
        echo $$ > pid-A; exec 3<>/dev/tcp/127.0.0.1/#{context.signal}; echo A >&3
        echo '[notice] SIGTERM received - shutting down'
        exit 0
        """)

      assert_started("A")
      assert {out, 143} = heavy(context, ["wait", a])
      assert out =~ "SIGTERM from an unknown sender"
      assert ticket(context, a)["exit"] == 143
    end
  end

  defp enqueue_script(context, script) do
    {output, 0} = heavy(context, ["enqueue", "--", "/bin/bash", "-c", script])
    output |> String.split("\n", trim: true) |> List.last() |> String.trim()
  end

  # A `/bin/sh` in its own directory that runs `command`, says `sent` and stays
  # until the test closes its port.
  defp sender(dir, command, env) do
    cwd = Path.join(dir, "sender")
    File.mkdir_p!(cwd)
    {real, 0} = System.cmd("pwd", ["-P"], cd: cwd)

    port =
      Port.open({:spawn_executable, "/bin/sh"}, [
        :binary,
        args: ["-c", command <> "; echo sent; read -r _"],
        cd: cwd,
        env: for({name, value} <- env, do: {to_charlist(name), to_charlist(value)})
      ])

    assert_receive {^port, {:data, "sent" <> _}}, 30_000
    {:os_pid, pid} = Port.info(port, :os_pid)
    {port, pid, String.trim(real)}
  end
end
