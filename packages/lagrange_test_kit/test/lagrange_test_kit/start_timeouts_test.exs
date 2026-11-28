defmodule LagrangeTestKit.StartTimeoutsTest do
  @moduledoc "`LagrangeTestKit.start/1` gives each test three minutes and each `assert_receive` three seconds."
  use ExUnit.Case, async: true
  # guards: a test slowed by a loaded machine is not stopped at the 60 s default

  @tag subject: "LagrangeTestKit.start/1/timeouts"
  test "the suite runs with the kit's timeouts" do
    config = ExUnit.configuration()

    assert config[:timeout] == LagrangeTestKit.Load.scale(180_000)
    assert config[:assert_receive_timeout] == LagrangeTestKit.Load.scale(3_000)
  end
end
