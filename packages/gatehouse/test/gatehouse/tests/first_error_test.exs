defmodule Gatehouse.Tests.FirstErrorTest do
  @moduledoc "A failed suite's summary names each failed lane's first error."
  # protects: a red run names its error without opening the lane log
  use ExUnit.Case, async: true

  alias Gatehouse.Tests.Lanes

  test "an exception names its location and message" do
    log = """
    ....

      1) test roadmap prints the roadmap (Lagrange.Loop.RoadmapTest)
         test/lagrange/loop/roadmap_test.exs:10
         ** (Mix.Error) the loop refused to start: the host profile holds the `accounts` entry `loop`
         code: File.cd!(root, fn ->
         stacktrace:
           (mix 1.20.4) lib/mix.ex:647: Mix.raise/2

      2) test another (Lagrange.Loop.RoadmapTest)
         test/lagrange/loop/roadmap_test.exs:30
         ** (RuntimeError) later
    """

    assert Lanes.first_error(log) ==
             "test/lagrange/loop/roadmap_test.exs:10: ** (Mix.Error) the loop refused to start: " <>
               "the host profile holds the `accounts` entry `loop`"
  end

  test "an assertion names its sides, not its code" do
    log = """
      1) test the task's --on refuses a name (Lagrange.Loop.RehearseOnHostTest)
         test/lagrange/loop/rehearse_on_host_test.exs:165
         Assertion with =~ failed
         code:  assert error.message =~ "no loop host is named nowhere"
         left:  "the loop refused to start"
         right: "no loop host is named nowhere"
         stacktrace:
           test/lagrange/loop/rehearse_on_host_test.exs:177: (test)
    """

    assert Lanes.first_error(log) ==
             "test/lagrange/loop/rehearse_on_host_test.exs:165: Assertion with =~ failed / " <>
               ~s(left:  "the loop refused to start" / right: "no loop host is named nowhere")
  end

  test "a log with no failure names none" do
    assert Lanes.first_error("Result: 3 passed\n") == nil
  end
end
