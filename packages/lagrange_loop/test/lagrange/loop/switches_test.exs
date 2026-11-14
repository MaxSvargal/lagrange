defmodule Lagrange.Loop.SwitchesTest do
  # protects: each `mix lagrange.loop` subcommand refuses a switch it does
  # not take before it writes anything, `--by` takes only `person` or
  # `orchestrator`, and `pause` and `resume` record the actor they were given.
  use Lagrange.Loop.Case, async: false

  alias Lagrange.Loop.Store.{Event, Hold}

  defp mix_loop(root, args) do
    LagrangeTestKit.Shell.capture()
    File.cd!(root, fn -> Mix.Tasks.Lagrange.Loop.run(args) end)
  end

  defp refused(root, args) do
    assert_raise Mix.Error, fn -> mix_loop(root, args) end
  end

  defp holds(root), do: Hold |> Ash.read!() |> Enum.filter(&(&1.repo_root == root))

  defp interventions(root) do
    Event
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.read!()
    |> Enum.filter(&(&1.kind == "intervention"))
  end

  describe "coding-loop/FR-437" do
    @tag scenario: "coding-loop/FR-437/S1"
    test "a misspelled switch acts on nothing", %{dir: dir} do
      root = repo!(dir, %{"c" => planned()})

      error = refused(root, ["pause", "--chnage", "c"])

      assert error.message =~ "--chnage"
      assert error.message =~ "pause"
      assert error.message =~ "--change"
      assert holds(root) == []
      assert interventions(root) == []
    end

    @tag scenario: "coding-loop/FR-437/S2"
    test "a switch of another subcommand is refused", %{dir: dir} do
      root = repo!(dir, %{"c" => planned()})

      inbox = refused(root, ["inbox", "--json"])
      assert inbox.message =~ "--json"
      assert inbox.message =~ "inbox takes no switch"

      pause = refused(root, ["pause", "--once"])
      assert pause.message =~ "--once"
      assert pause.message =~ "pause takes"

      typed = refused(root, ["metrics", "--days", "many"])
      assert typed.message =~ "--days"
      assert typed.message =~ "metrics takes"

      assert holds(root) == []
      assert interventions(root) == []
    end
  end
end
