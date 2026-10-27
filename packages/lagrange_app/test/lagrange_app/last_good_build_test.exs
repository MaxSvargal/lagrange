# guards: studio/FR-419
defmodule LagrangeApp.LastGoodBuildTest do
  use ExUnit.Case, async: true

  import ExUnit.CaptureIO

  alias LagrangeApp.LastGoodBuild

  @compile_error "== Compilation error in file lib/test_web/page.ex ==\n"

  test "a failed compile lets the request through and writes its output" do
    output =
      capture_io(fn ->
        assert LastGoodBuild.reload(TestWeb.Endpoint,
                 reloader: fn _, _ -> {:error, @compile_error} end
               ) ==
                 :ok
      end)

    assert output == @compile_error
  end

  test "the inner reloader gets the endpoint and the options without :reloader" do
    inner = fn endpoint, opts ->
      send(self(), {:reloaded, endpoint, opts})
      :ok
    end

    assert LastGoodBuild.reload(TestWeb.Endpoint, reloader: inner, reloadable_apps: [:test]) ==
             :ok

    assert_received {:reloaded, TestWeb.Endpoint, [reloadable_apps: [:test]]}
  end
end
