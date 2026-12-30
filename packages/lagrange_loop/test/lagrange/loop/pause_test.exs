defmodule Lagrange.Loop.PauseTest do
  # protects: coding-loop/FR-011 an agent lifts no hold a person placed.
  use Lagrange.Loop.Case, async: false, reason: "changes the process working directory"

  import ExUnit.CaptureIO

  alias Lagrange.Loop.Watch

  defp loop!(root, args),
    do: File.cd!(root, fn -> capture_io(fn -> Mix.Tasks.Lagrange.Loop.run(args) end) end)

  @tag scenario: "coding-loop/FR-011/S4"
  test "an agent resumes", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})
    root = File.cd!(root, fn -> File.cwd!() end)
    loop!(root, ["pause", "--reason", "stock count"])

    LagrangeTestKit.Env.with_env(%{"GATEHOUSE_ACTOR" => "agent"})

    for args <- [["resume"], ["resume", "--by", "orchestrator"], ["resume", "--change", "c"]] do
      assert_raise Mix.Error, ~r/GATEHOUSE_ACTOR is agent/, fn -> loop!(root, args) end
    end

    assert Watch.paused(root) =~ "stock count"

    LagrangeTestKit.Env.with_env(%{"GATEHOUSE_ACTOR" => "person"})
    assert loop!(root, ["resume"]) =~ "lifted 1 hold(s)"
    assert Watch.paused(root) == nil
  end
end
