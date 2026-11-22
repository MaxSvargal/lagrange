defmodule Lagrange.Loop.LedgerRepeatsTest do
  use Lagrange.Loop.Case, async: false, reason: "changes the process working directory"

  import ExUnit.CaptureIO

  alias Lagrange.Loop.Orchestrator

  defp decision!(root, key, actor, data) do
    {:ok, _} =
      Orchestrator.put(root, "decision", key, data["what"],
        env: %{"GATEHOUSE_ACTOR" => actor},
        data:
          Map.merge(
            %{"why" => "it recurs", "evidence" => ["a.ex"], "undo" => "none"},
            data
          )
      )
  end

  defp repeats!(root) do
    File.cd!(root, fn ->
      capture_io(fn -> Mix.Tasks.Lagrange.Loop.run(~w(ledger repeats --json)) end)
    end)
    |> JSON.decode!()
  end

  @tag scenario: "coding-loop/FR-702/S1"
  test "three flake reruns form one shape with its keys", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})

    for n <- 1..3,
        do:
          decision!(root, "rerun:c-#{n}", "orchestrator", %{
            "what" => "rerun the unit step",
            "command" => "rerun",
            "class" => "flake"
          })

    decision!(root, "lane:c", "orchestrator", %{"what" => "open a lane", "class" => "plan"})

    assert [
             %{
               "command" => "rerun",
               "subject" => "rerun",
               "class" => "flake",
               "count" => 3,
               "keys" => keys,
               "delegate" => true
             },
             %{"command" => "open", "count" => 1, "delegate" => false}
           ] = repeats!(root)

    assert Enum.sort(keys) == ~w(rerun:c-1 rerun:c-2 rerun:c-3)
  end

  @tag scenario: "coding-loop/FR-702/S2"
  test "a person's relayed decisions form no shape", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})

    for n <- 1..3,
        do:
          decision!(root, "accept:c-#{n}", "person", %{
            "what" => "accept the hand-back",
            "command" => "accept",
            "class" => "review"
          })

    assert repeats!(root) == []
  end
end
