defmodule LagrangeApp.ReadersTest do
  use ExUnit.Case, async: true

  test "without the test switch each reader is the plain call" do
    assert LagrangeApp.Config.get_env(:lagrange_app, :no_such_key, :fallback) == :fallback
    assert LagrangeApp.Env.get("AXONN_APP_NO_SUCH_VARIABLE", "fallback") == "fallback"
    assert LagrangeApp.Env.get("PATH") == System.get_env("PATH")
    assert %DateTime{time_zone: "Etc/UTC"} = LagrangeApp.Clock.now()
    assert LagrangeApp.Port.impl(:mailer, __MODULE__) == __MODULE__
  end
end
