defmodule AxonnApp.ReadersTest do
  use ExUnit.Case, async: true

  test "without the test switch each reader is the plain call" do
    assert AxonnApp.Config.get_env(:axonn_app, :no_such_key, :fallback) == :fallback
    assert AxonnApp.Env.get("AXONN_APP_NO_SUCH_VARIABLE", "fallback") == "fallback"
    assert AxonnApp.Env.get("PATH") == System.get_env("PATH")
    assert %DateTime{time_zone: "Etc/UTC"} = AxonnApp.Clock.now()
    assert AxonnApp.Port.impl(:mailer, __MODULE__) == __MODULE__
  end
end
