defmodule Lagrange.Loop.HealthPass.BareCheckoutTest do
  # protects: deployment/FR-2625 a loop checkout the units collector found marked bare,
  # repaired or not, is one bare:PATH alert of the health pass naming core.bare
  use ExUnit.Case, async: true

  alias Lagrange.Loop.HealthPass.BareCheckout

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @tag scenario: "deployment/FR-2625/S3"
  test "a repaired and an unrepaired bare checkout are each an alert", %{tmp_dir: dir} do
    File.write!(
      Path.join(dir, "bare-gate.txt"),
      "repaired /home/gate/loops/lagrange\nunrepaired /home/gate/loops/resher could not lock config\n"
    )

    assert [repaired, unrepaired] = BareCheckout.findings(dir)
    assert repaired.key == "bare:/home/gate/loops/lagrange"
    assert repaired.cause =~ "core.bare = true"
    assert repaired.cause =~ "set it back to false"
    assert unrepaired.key == "bare:/home/gate/loops/resher"
    assert unrepaired.cause =~ "could not lock config"
    assert unrepaired.act =~ "git -C /home/gate/loops/resher config core.bare false"
  end

  test "no collector directory, or an empty file, finds nothing", %{tmp_dir: dir} do
    assert BareCheckout.findings(nil) == []
    File.write!(Path.join(dir, "bare-gate.txt"), "")
    assert BareCheckout.findings(dir) == []
  end
end
