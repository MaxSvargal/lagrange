defmodule Gatehouse.HeavyWallTest do
  use ExUnit.Case, async: true

  # protects: testing/FR-9163, a queued run whose enqueuer gave no timeout ends at heavy: [wall_s:] with exit 124 even
  # while it uses CPU, so the quiet bound of testing/FR-1356 never fires, and the next run starts

  import Gatehouse.HeavyQueueFixture

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 180_000

  @tag scenario: "testing/FR-9163/S1"
  test "a busy run with no timeout ends at the wall time and B starts", %{tmp_dir: dir} do
    context = queue(dir)

    File.write!(
      Path.join(dir, ".gatehouse.exs"),
      "[heavy_run: [docker_free_floor: 0], heavy: [wall_s: 3]]\n"
    )

    a =
      enqueue_script(context, """
      echo $$ > pid-A; exec 3<>/dev/tcp/127.0.0.1/#{context.signal}; echo A >&3
      while :; do :; done
      """)

    assert_started("A")
    b = enqueue(context, "B", hold: false)

    assert {out, 124} = heavy(context, ["wait", a])
    assert out =~ "the run's timeout passed; stopping it"
    assert ticket(context, a)["timed_out"]
    assert ticket(context, a)["timeout_ms"] == 3000

    assert_started("B")
    assert {_, 0} = heavy(context, ["wait", b])
  end

  @tag scenario: "testing/FR-9163/S2"
  test "an enqueuer's timeout wins and wall_s nil leaves a run unbounded", %{tmp_dir: dir} do
    context = queue(dir)
    File.write!(Path.join(dir, ".gatehouse.exs"), "[heavy_run: [docker_free_floor: 0]]\n")
    a = enqueue(context, "A", [hold: false], ["--timeout", "2"])
    assert ticket(context, a)["timeout_ms"] == 120_000
    assert {_, 0} = heavy(context, ["wait", a])

    b = enqueue(context, "B", hold: false)
    assert ticket(context, b)["timeout_ms"] == 14_400_000
    assert {_, 0} = heavy(context, ["wait", b])

    File.write!(
      Path.join(dir, ".gatehouse.exs"),
      "[heavy_run: [docker_free_floor: 0], heavy: [wall_s: nil]]\n"
    )

    c = enqueue(context, "C", hold: false)
    assert ticket(context, c)["timeout_ms"] == nil
    assert {_, 0} = heavy(context, ["wait", c])
  end
end
