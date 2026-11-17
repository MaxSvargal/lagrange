defmodule Gatehouse.HeavyHangTest do
  # Sync: each test holds loopback ports it found by closing probes.
  use ExUnit.Case, async: false

  # protects: testing/FR-1356, the queue ends a run that printed nothing and used no CPU for hang_minutes with exit 124 and a heavy_end event, leaves a busy or talking run alone, and hang_minutes 0 turns the check off

  import Gatehouse.HeavyQueueFixture

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 180_000

  describe "testing/FR-1356/S1" do
    @describetag scenario: "testing/FR-1356/S1"

    test "a silent idle run ends 124 as hung, leaves a heavy_end event and B starts", %{
      tmp_dir: dir
    } do
      context = queue(dir)
      hang(context, 0.05)
      a = enqueue(context, "A")
      assert_started("A")
      b = enqueue(context, "B", hold: false)

      assert {out, 124} = heavy(context, ["wait", a])
      assert out =~ "hung: printed nothing and used no CPU for 0.05 minutes"
      assert ticket(context, a)["hung"]
      refute alive?(command_pid(context, "A"))

      events = dir |> Path.join(".git/gatehouse/events.jsonl") |> File.read!()

      assert [event] =
               for(
                 line <- String.split(events, "\n", trim: true),
                 event = JSON.decode!(line),
                 event["kind"] == "heavy_end",
                 do: event
               )

      assert event["data"]["end"] == "hung"
      assert is_integer(event["data"]["quiet_ms"])

      assert_started("B")
      assert {_, 0} = heavy(context, ["wait", b])
    end
  end

  describe "testing/FR-1356/S2" do
    @describetag scenario: "testing/FR-1356/S2"

    test "a busy run and a talking run are left alone while an idle one ends hung", %{
      tmp_dir: dir
    } do
      context = queue(dir, 3)
      hang(context, 0.05)

      a =
        enqueue_script(context, """
        echo $$ > pid-A; exec 3<>/dev/tcp/127.0.0.1/#{context.signal}; echo A >&3
        while :; do :; done
        """)

      assert_started("A")

      b =
        enqueue_script(context, """
        echo $$ > pid-B; exec 3<>/dev/tcp/127.0.0.1/#{context.signal}; echo B >&3
        while :; do echo B-tick; sleep 0.2; done
        """)

      assert_started("B")
      c = enqueue(context, "C")
      assert_started("C")

      try do
        assert {_, 124} = heavy(context, ["wait", c])
        assert ticket(context, a)["state"] == "running"
        assert ticket(context, b)["state"] == "running"
      after
        heavy(context, ["cancel", a])
        heavy(context, ["cancel", b])
      end
    end
  end

  describe "testing/FR-1356/S3" do
    @describetag scenario: "testing/FR-1356/S3"

    test "a run enqueued under hang_minutes 0 is left alone", %{tmp_dir: dir} do
      context = queue(dir, 2)
      hang(context, 0)
      a = enqueue(context, "A")
      holder = assert_started("A")
      hang(context, 0.05)
      c = enqueue(context, "C")
      assert_started("C")

      assert {_, 124} = heavy(context, ["wait", c])
      assert ticket(context, a)["state"] == "running"
      assert ticket(context, a)["hang_ms"] == 0
      release(holder)
      assert {_, 0} = heavy(context, ["wait", a])
    end
  end

  defp hang(context, minutes) do
    File.write!(
      Path.join(context.dir, ".gatehouse.exs"),
      "[heavy_run: [docker_free_floor: 0, hang_minutes: #{minutes}]]\n"
    )
  end
end
