defmodule Gatehouse.HeavyReproofTest do
  use ExUnit.Case, async: true

  import Gatehouse.HeavyQueueFixture

  # protects: testing/FR-1299, a queued re-proof is admitted before queued whole runs, oldest first within each class, and no more than two in a row while a whole run waits

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 180_000

  defp reproof(context, name), do: enqueue(context, name, [], ["--class", "reproof"])

  @tag scenario: "testing/FR-1299/S1"
  test "a re-proof goes before queued whole runs", %{tmp_dir: dir} do
    context = queue(dir)
    _holder = enqueue(context, "A")
    holder = assert_started("A")
    w1 = enqueue(context, "W1")
    _w2 = enqueue(context, "W2")
    r = reproof(context, "R")

    assert ticket(context, r)["class"] == "reproof"
    assert ticket(context, w1)["class"] == "whole"

    release(holder)
    running = assert_started("R")
    assert {out, 0} = heavy(context, ["status"])
    assert out =~ ~r/#{r}.*reproof/
    assert out =~ ~r/1\. #{w1}.*whole/

    release(running)
    release(assert_started("W1"))
    release(assert_started("W2"))
  end

  @tag scenario: "testing/FR-1299/S2"
  test "whole runs are not starved", %{tmp_dir: dir} do
    context = queue(dir)
    _holder = enqueue(context, "A")
    holder = assert_started("A")
    _w = enqueue(context, "W")
    _r1 = reproof(context, "R1")
    _r2 = reproof(context, "R2")
    _r3 = reproof(context, "R3")

    release(holder)
    release(assert_started("R1"))
    release(assert_started("R2"))
    release(assert_started("W"))
    release(assert_started("R3"))
  end
end
