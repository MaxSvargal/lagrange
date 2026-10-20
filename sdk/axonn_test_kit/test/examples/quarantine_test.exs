defmodule KitTest.Examples.QuarantineTest do
  use KitTest.Case, async: true

  @tag :quarantine
  test "a quarantined test runs only with --only quarantine" do
    assert KitTest.greeting() == "hello"
  end

  test "the suite's start excluded the quarantine tier" do
    refute Axonn.TestKit.on?(:quarantine)
  end
end
