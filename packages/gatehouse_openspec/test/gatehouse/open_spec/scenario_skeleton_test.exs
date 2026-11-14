defmodule Gatehouse.OpenSpec.ScenarioSkeletonTest do
  # protects: testing/FR-018
  use ExUnit.Case, async: false
  # Sync: node_cwd -- the task finds its root from the working directory.

  import ExUnit.CaptureIO
  import Gatehouse.OpenSpec.TreeFixture

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @routing """
  # routing

  ## Requirements

  ### Requirement: `fixture-routing/FR-001` — a request finds its route

  The router SHALL pick one route.

  #### Scenario: a known path is routed {#fixture-routing/FR-001/S1}
  - **WHEN** a request for `/orders` arrives
  - **THEN** the orders route answers
  """

  setup %{tmp_dir: root} do
    cwd = File.cwd!()
    File.cd!(root)
    on_exit(fn -> File.cd!(cwd) end)
    config(root, [])

    put(root, "openspec/specs/routing/spec.md", @routing)
    File.mkdir_p!(Path.join(root, "openspec/changes"))
    :ok
  end

  defp task(argv),
    do: capture_io(fn -> Mix.Tasks.Gatehouse.Openspec.ScenarioSkeleton.run(argv) end)

  @tag scenario: "testing/FR-018/S1"
  test "the skeleton is keyed to the scenario, named by its title, and fails unchanged", %{
    tmp_dir: root
  } do
    printed = task(["fixture-routing/FR-001/S1"])

    assert printed =~ ~s(@tag scenario: "fixture-routing/FR-001/S1")
    assert printed =~ "# - **WHEN** a request for `/orders` arrives"

    file = Path.join(root, "skeleton_test.exs")
    File.write!(file, printed)
    [{module, _}] = Code.compile_file(file)
    fun = :"test a known path is routed"
    assert function_exported?(module, fun, 1)

    error = assert_raise ExUnit.AssertionError, fn -> apply(module, fun, [%{}]) end
    assert error.message =~ "body not written: fixture-routing/FR-001/S1"
  end

  @tag scenario: "testing/FR-018/S2"
  test "an unknown scenario fails naming the id and prints no test" do
    printed =
      capture_io(fn ->
        error =
          assert_raise Mix.Error, fn ->
            Mix.Tasks.Gatehouse.Openspec.ScenarioSkeleton.run(["fixture-routing/FR-999/S9"])
          end

        send(self(), {:message, error.message})
      end)

    assert_received {:message, message}
    assert message =~ "fixture-routing/FR-999/S9"
    refute printed =~ "test \""
  end

  test "an active change's scenario is found, and an action prints an examples companion", %{
    tmp_dir: root
  } do
    change(root, "add-redirects", %{
      "specs/routing/spec.md" =>
        "## ADDED Requirements\n\n### Requirement: `fixture-routing/FR-002` — a moved path redirects\n\n#### Scenario: an old path redirects {#fixture-routing/FR-002/S1}\n- **THEN** 301\n"
    })

    printed = task(["fixture-routing/FR-002/S1", "--action", "Shop.Router.route"])

    assert printed =~ "use Lagrange.Examples, for: {Shop.Router, :route}"
    assert printed =~ "# an old path redirects"
    assert printed =~ "example :scenario_fixture_routing_fr_002_s1 do"
  end
end
