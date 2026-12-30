defmodule LagrangeTestKit.PreloadTest do
  @moduledoc """
  `LagrangeTestKit.start/1` loads every module of the suite's applications
  before the first test. The node has one code server: a module first called
  inside a test is loaded through it, behind every other test doing the same,
  and on a loaded machine that queue outlasted a test's 60 s timeout.
  """
  use ExUnit.Case, async: true
  # guards: no test waits on the code server to load a module of its suite

  @tag subject: "LagrangeTestKit.start/1/preloads-every-module"
  test "every module of the kit's application is loaded before a test runs" do
    unloaded = Enum.reject(Application.spec(:lagrange_test_kit, :modules), &:code.is_loaded/1)

    assert unloaded == []
  end

  # guards: a test VM holds no code of an application that is loaded and never started
  # Fault-injection: lib/lagrange_test_kit.ex - suite_modules/0 reads loaded_applications/0
  # Caught-by: test/lagrange_test_kit/preload_test.exs "an application that is not started is left out"
  test "an application that is not started is left out" do
    :ok = :application.load({:application, :kit_idle, [vsn: ~c"1", modules: [KitIdle]]})
    on_exit(fn -> :application.unload(:kit_idle) end)

    refute KitIdle in LagrangeTestKit.suite_modules()
  end
end
