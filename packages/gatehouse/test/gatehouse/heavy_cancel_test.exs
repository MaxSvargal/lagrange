defmodule Gatehouse.HeavyCancelTest do
  # Sync: each test holds loopback ports it found by closing probes.
  use ExUnit.Case, async: false

  # protects: deployment/FR-393/S6, a queued heavy run is ended by `cancel` with exit 130 and a note
  # protects: testing/FR-1354, `cancel` stops a running heavy run and every process it started, names the cancelling process and the note, and refuses an ended, lost or unknown run with exit 2

  import Gatehouse.HeavyQueueFixture

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 180_000

  describe "deployment/FR-393/S6" do
    @describetag scenario: "deployment/FR-393/S6"

    test "a queued ticket cancelled with a note makes wait exit 130 and holds the note", %{
      tmp_dir: dir
    } do
      context = queue(dir)
      enqueue(context, "H")
      holder = assert_started("H")
      a = enqueue(context, "A", hold: false)

      assert {out, 0} = heavy(context, ["cancel", a, "--note", "superseded by B"])
      assert out =~ "cancelled #{a}"

      ended = ticket(context, a)
      assert ended["state"] == "ended"
      assert ended["exit"] == 130

      assert {waited, 130} = heavy(context, ["wait", a])
      assert waited =~ "superseded by B"

      release(holder)
      refute_started(1_500)
    end

    test "an unknown id is refused with exit 2", %{tmp_dir: dir} do
      context = queue(dir)
      assert {out, 2} = heavy(context, ["cancel", "zz"])
      assert out =~ "no run with id zz"
    end
  end

  describe "testing/FR-1354/S1" do
    @describetag scenario: "testing/FR-1354/S1"

    test "a running run cancelled by its id ends 130 naming the cancel, its child gone, B next",
         %{tmp_dir: dir} do
      context = queue(dir)

      a =
        enqueue_script(context, """
        echo $$ > pid-A; sleep 300 & echo $! > child-A
        exec 3<>/dev/tcp/127.0.0.1/#{context.signal}; echo A >&3
        wait
        """)

      assert_started("A")
      b = enqueue(context, "B", hold: false)
      command = command_pid(context, "A")
      child = context.dir |> Path.join("child-A") |> File.read!() |> String.trim()
      assert alive?(command) and alive?(child)

      cwd = Path.join(dir, "elsewhere")
      File.mkdir_p!(cwd)
      assert {out, 0} = heavy(context, ["cancel", a, "--note", "wrong sha"], cd: cwd)
      assert out =~ "cancelled #{a}"
      assert ticket(context, a)["state"] == "ended"

      assert {waited, 130} = heavy(context, ["wait", a])
      ending = waited |> String.split("\n") |> Enum.find(&(&1 =~ "heavy run #{a}:"))
      assert ending =~ ~r/cancelled by pid \d+ \(.*cancel.*\) in #{Regex.escape(cwd)}: wrong sha/
      refute alive?(command)
      refute alive?(child)

      assert_started("B")
      assert {_, 0} = heavy(context, ["wait", b])
    end
  end

  describe "testing/FR-1354/S2" do
    @describetag scenario: "testing/FR-1354/S2"

    test "an ended or lost ticket is refused with exit 2 and left unchanged", %{tmp_dir: dir} do
      context = queue(dir)
      ended = enqueue(context, "E", hold: false, exit: 3)
      assert {_, 3} = heavy(context, ["wait", ended])
      before_ended = ticket(context, ended)

      assert {out, 2} = heavy(context, ["cancel", ended])
      assert out =~ "ended"
      assert ticket(context, ended) == before_ended

      lost = Map.put(before_ended, "state", "lost")
      File.write!(Path.join(context.queue, "#{ended}.json"), JSON.encode!(lost))
      assert {out, 2} = heavy(context, ["cancel", ended])
      assert out =~ "lost"
      assert ticket(context, ended) == lost
    end
  end
end
