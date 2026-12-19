defmodule Lagrange.Loop.SwitchesTest do
  # protects: each `mix lagrange.loop` subcommand refuses a switch it does
  # not take before it writes anything, `--by` takes only `person` or
  # `orchestrator`, and `pause` and `resume` record the actor they were given.
  use Lagrange.Loop.Case, async: false

  alias Lagrange.Loop.Status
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

      assert inbox.message =~
               "inbox takes --for TEXT, --critical, --wait N, --client TEXT, --from-start"

      react = refused(root, ["react", "--json"])
      assert react.message =~ "react takes no switch"

      claim = refused(root, ["claim", "c", "--json"])
      assert claim.message =~ "--json"
      assert claim.message =~ "claim takes --branch TEXT"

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

  describe "an unknown command" do
    test "prints the usage before the host profile is read", %{dir: dir} do
      root = repo!(dir, %{"c" => planned()})
      path = Path.join(dir, "loop_host.exs")
      File.write!(path, "[name: ")
      LagrangeTestKit.Env.with_env(%{"LAGRANGE_LOOP_HOST" => path})

      error = refused(root, ["stauts"])

      assert error.message =~ "usage: mix lagrange.loop"
      refute error.message =~ "refused to start"
    end
  end

  describe "coding-loop/FR-438" do
    @tag scenario: "coding-loop/FR-438/S1"
    test "the orchestrator pauses and resumes", %{dir: dir} do
      root = repo!(dir, %{"c" => planned()})

      mix_loop(root, [
        "pause",
        "--by",
        "orchestrator",
        "--reason",
        "deploy window",
        "--lift",
        "the deploy ends"
      ])

      assert [hold] = holds(root)
      assert hold.target == "all"
      assert hold.by == "orchestrator"
      assert Status.report(root) =~ "set by orchestrator: deploy window"

      mix_loop(root, ["resume", "--by", "orchestrator"])

      assert [lifted] = holds(root)
      assert lifted.lifted_by == "orchestrator"

      assert [_, _] = events = interventions(root)
      assert Enum.sort(Enum.map(events, & &1.data["command"])) == ["pause", "resume"]
      assert Enum.all?(events, &(&1.data["by"] == "orchestrator"))
    end

    @tag scenario: "coding-loop/FR-438/S2"
    test "an unknown actor is refused", %{dir: dir} do
      root = repo!(dir, %{"c" => planned()})

      error = refused(root, ["pause", "--by", "robot"])

      assert error.message =~ "robot"
      assert holds(root) == []
      assert interventions(root) == []
    end
  end
end
