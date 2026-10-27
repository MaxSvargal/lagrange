defmodule KitTest.Examples.QuarantineTest do
  use KitTest.Case, async: true

  @tag :quarantine
  test "a quarantined test runs only with --only quarantine" do
    assert KitTest.greeting() == "hello"
  end

  test "the suite's start excluded the quarantine tier" do
    refute LagrangeTestKit.on?(:quarantine)
  end

  @tag subject: "testing/FR-050/S1/kit-excludes-quarantine"
  test "the tier registry and the kit's exclusions hold the quarantine tag" do
    assert :quarantine in LagrangeTestKit.Tiers.tags()
    assert :quarantine in LagrangeTestKit.exclusions([tiers: []], %{})
  end
end
