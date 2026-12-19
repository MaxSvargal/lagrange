defmodule Lagrange.Loop.ResumeReasonTest do
  # protects: coding-loop/FR-2065 every resume takes --reason, records it on
  # the hold's lift and status prints it beside the lift.
  use Lagrange.Loop.Case,
    async: false,
    reason:
      "pause, resume and status run mix lagrange.loop in the repository, which changes the process cwd"

  import ExUnit.CaptureIO

  alias Lagrange.Loop.Store.Hold

  defp loop!(root, args) do
    File.cd!(root, fn -> capture_io(fn -> Mix.Tasks.Lagrange.Loop.command(args, []) end) end)
  end

  defp holds(root) do
    Hold |> Ash.read!() |> Enum.filter(&(&1.repo_root == root and &1.target == "change:c"))
  end

  @tag scenario: "coding-loop/FR-2065/S1"
  test "a change resumed with a reason shows it", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})

    loop!(root, ["pause", "--change", "c", "--reason", "worked locally"])
    assert [%{lifted_at: nil}] = holds(root)

    out = loop!(root, ["resume", "--change", "c", "--reason", "host moved to 178"])
    assert out =~ "lifted 1 hold(s) of change c"
    assert [%{lifted_at: %DateTime{}, reason: reason}] = holds(root)
    refute reason =~ "host moved to 178"

    status = loop!(root, ["status"])
    assert [_, lifts] = String.split(status, "Lifts:\n", parts: 2)
    assert lifts =~ ~r/^  change:c: lifted by person \d+m ago: host moved to 178$/m
  end
end
