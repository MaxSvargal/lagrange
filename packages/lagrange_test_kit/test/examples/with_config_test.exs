defmodule KitTest.Examples.WithConfigTest do
  use KitTest.Case, async: true

  test "with_config sets the test's configuration, seen by the processes it starts" do
    with_config(:lagrange_test_kit, greeting: "bonjour")

    assert KitTest.greeting() == "bonjour"
    assert Task.async(&KitTest.greeting/0) |> Task.await() == "bonjour"
  end

  test "another test reads the configuration the suite was started with" do
    assert KitTest.greeting() == "hello"
  end

  @tag config: [lagrange_test_kit: [greeting: "tagged"]]
  test "the config tag is the same declaration" do
    assert KitTest.greeting() == "tagged"
  end
end
