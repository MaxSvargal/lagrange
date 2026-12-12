defmodule Lagrange.Loop.HealthPass.LoopCheckoutTest do
  # protects: deployment/FR-2767 a loop checkout the units collector found off its base branch or
  # holding commits its mirror lacks is one checkout: alert of the health pass naming the checkout
  use ExUnit.Case, async: true

  alias Lagrange.Loop.HealthPass.LoopCheckout

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @tag scenario: "deployment/FR-2767/S2"
  test "a detached checkout, one on another branch and one ahead of its mirror are each an alert",
       %{tmp_dir: dir} do
    File.write!(
      Path.join(dir, "checkout-gate.txt"),
      "off /home/gate/loops/resher detached main\n" <>
        "off /home/gate/loops/lagrange topic main\n" <>
        "ahead /home/gate/loops/resher 2\n"
    )

    assert [detached, topic, ahead] = LoopCheckout.findings(dir)
    assert detached.key == "checkout:off:/home/gate/loops/resher"
    assert detached.cause =~ "/home/gate/loops/resher is on a detached HEAD, not on its base main"
    assert topic.cause =~ "on topic, not on its base main"
    assert ahead.key == "checkout:ahead:/home/gate/loops/resher"
    assert ahead.cause =~ "holds 2 commit(s) its mirror lacks"
    assert ahead.act =~ "push the commits from a work checkout to the mirror"
  end

  test "no collector directory, or an empty file, finds nothing", %{tmp_dir: dir} do
    assert LoopCheckout.findings(nil) == []
    File.write!(Path.join(dir, "checkout-gate.txt"), "")
    assert LoopCheckout.findings(dir) == []
  end
end
