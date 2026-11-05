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
end
