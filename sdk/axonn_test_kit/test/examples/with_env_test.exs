defmodule KitTest.Examples.WithEnvTest do
  use KitTest.Case, async: true

  test "with_env declares OS variables for this test without writing the node's" do
    with_env(%{"KIT_REGION" => "eu-west"})

    assert KitTest.region() == "eu-west"
    assert System.get_env("KIT_REGION") == nil
  end

  test "a nil value reads as unset" do
    with_env(%{"KIT_REGION" => nil})
    assert KitTest.region() == "none"
  end
end
