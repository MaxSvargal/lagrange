defmodule Gatehouse.HeavyRun.HotfixQueueTest do
  use ExUnit.Case, async: true

  import Gatehouse.HeavyQueueFixture

  # protects: testing/FR-1499, a hotfix ticket is admitted before any ticket that is not one, a running run is not stopped, and the rest keep their order

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 180_000

  @tag scenario: "testing/FR-1499/S1"
  test "a hotfix ticket overtakes older queued tickets", %{tmp_dir: dir} do
    context = queue(dir)
    _holder = enqueue(context, "A")
    holder = assert_started("A")
    _b = enqueue(context, "B")
    _c = enqueue(context, "C")
    hotfix = enqueue(context, "H", [], ["--hotfix"])

    assert ticket(context, hotfix)["hotfix"] == true
    assert {out, 0} = heavy(context, ["status"])
    assert out =~ ~r/#{hotfix}.*hotfix/

    release(holder)
    release(assert_started("H"))
    release(assert_started("B"))
    release(assert_started("C"))
  end

  @tag scenario: "testing/FR-1499/S2"
  test "a running run is not stopped for a hotfix ticket", %{tmp_dir: dir} do
    context = queue(dir)
    running = enqueue(context, "A")
    holder = assert_started("A")
    pid = command_pid(context, "A")
    _hotfix = enqueue(context, "H", [], ["--hotfix"])

    refute_started(3_000)
    assert alive?(pid)
    assert ticket(context, running)["state"] == "running"

    release(holder)
    release(assert_started("H"))
  end
end
