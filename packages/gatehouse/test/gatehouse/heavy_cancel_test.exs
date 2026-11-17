defmodule Gatehouse.HeavyCancelTest do
  # Sync: each test holds loopback ports it found by closing probes.
  use ExUnit.Case, async: false

  # protects: deployment/FR-393/S6, a queued heavy run is ended by `cancel` with exit 130 and a note, and a run that is not queued is refused and left as it is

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

    test "a running, ended or lost ticket is refused with exit 2 and left unchanged", %{
      tmp_dir: dir
    } do
      context = queue(dir)
      running = enqueue(context, "H")
      holder = assert_started("H")
      before_running = ticket(context, running)

      assert {out, 2} = heavy(context, ["cancel", running])
      assert out =~ "running"
      assert ticket(context, running) == before_running

      ended = enqueue(context, "E", hold: false, exit: 3)
      release(holder)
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

    test "an unknown id is refused with exit 2", %{tmp_dir: dir} do
      context = queue(dir)
      assert {out, 2} = heavy(context, ["cancel", "zz"])
      assert out =~ "no run with id zz"
    end
  end
end
