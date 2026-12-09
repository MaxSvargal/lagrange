defmodule Lagrange.Loop.StandCommandTest do
  # protects: coding-loop/FR-2188 the stand runs a scenario from one command and reports it
  use Lagrange.Loop.Case, async: true

  @moduletag timeout: 300_000

  setup do
    LagrangeTestKit.Shell.capture()
  end

  @tag scenario: "coding-loop/FR-2188/S1"
  test "the command runs one scenario and reports it", %{dir: dir} do
    scratch = Path.join(dir, "scratch")

    try do
      Mix.Tasks.Lagrange.Stand.run(["run", "empty_resumed_turn", "--scratch", scratch])
    rescue
      e in Mix.Error -> assert e.message =~ "1 of 1 stand scenario(s) failed"
    end

    assert_received {:mix_shell, :info, [line]}
    assert line =~ ~r/^empty_resumed_turn (pass|fail) ticks \d+ spent \d+/
    refute File.exists?(Path.join(scratch, "empty_resumed_turn"))
  end
end
