defmodule Gatehouse.GatesPrunedPathsTest do
  # protects: every gatehouse module is loaded before a gate's steps run, so a
  # step that prunes gatehouse's code path, as an umbrella app's in-process
  # compile does, leaves the gate able to judge it.
  use ExUnit.Case, async: true

  alias Gatehouse.{Gates, Step}

  test "a gate loads every gatehouse module before its first step" do
    modules = Application.spec(:gatehouse, :modules)
    test = self()

    seen = fn _argv ->
      send(test, {:unloaded, Enum.reject(modules, &:code.is_loaded/1)})
      :ok
    end

    [result] = Gates.run([%Step{name: "seen", run: seen, fix: {:edit, "x"}}])

    assert result.status == :ok
    assert_received {:unloaded, []}
  end
end
