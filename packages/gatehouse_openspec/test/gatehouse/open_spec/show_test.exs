defmodule Gatehouse.OpenSpec.ShowTest do
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture, only: [put: 3, config: 2, change: 3]

  alias Gatehouse.OpenSpec.Show

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: root} do
    config(root,
      trees: ["apps"],
      source_dirs: ["lib", "test/support"],
      unlinked: "unlinked.baseline"
    )

    put(root, "openspec/specs/fixture-routing/spec.md", """
    ## Requirements

    ### Requirement: `fixture-routing/FR-001` — a route resolves

    A host SHALL resolve to its app.

    #### Scenario: a known host resolves {#fixture-routing/FR-001/S1}
    - **WHEN** a known host is asked for
    - **THEN** its app answers

    #### Scenario: an unknown host is refused {#fixture-routing/FR-001/S2}
    - **WHEN** an unknown host is asked for
    - **THEN** nothing answers

    ### Requirement: `fixture-routing/FR-002` — a route has a timeout

    #### Scenario: a slow app times out {#fixture-routing/FR-002/S1}
    - **WHEN** the app is slow
    - **THEN** the route times out

    ### Requirement: `fixture-routing/FR-005` — a route logs

    #### Scenario: a request is logged {#fixture-routing/FR-005/S1}
    - **WHEN** a request arrives
    - **THEN** it is logged
    """)

    put(root, "apps/a/test/route_test.exs", """
    defmodule A.RouteTest do
      use ExUnit.Case, async: true

      @tag subject: "fixture-routing/FR-001/S1"
      test "resolves", do: :ok
    end
    """)

    change(root, "time-out-routes", %{
      "specs/fixture-routing/spec.md" =>
        "## MODIFIED Requirements\n\n### Requirement: `fixture-routing/FR-001` — a route resolves\n"
    })

    put(root, "unlinked.baseline", "")
    %{root: root}
  end

  @tag subject: "verification/FR-080/S1"
  test "a requirement prints its text, each scenario's linked tests, and unlinked ones",
       %{root: root} do
    assert {:ok, text} = Show.render(root, "fixture-routing/FR-001")

    assert text =~ "A host SHALL resolve to its app."

    assert text =~
             ~r/known host resolves.*\n.*\n.*\n  Linked tests:\n  - apps\/a\/test\/route_test.exs:5/

    assert text =~ ~r/unknown host is refused.*\n.*\n.*\n  Linked tests: unlinked/
    assert text =~ "Spec: openspec/specs/fixture-routing/spec.md"
    assert text =~ "Active changes: time-out-routes"
    refute text =~ "FR-002"
  end

  @tag subject: "verification/FR-080/S2"
  test "a capability prints one index line per requirement", %{root: root} do
    assert {:ok, text} = Show.render(root, "fixture-routing")

    assert text =~ "# fixture-routing (openspec/specs/fixture-routing/spec.md)"
    assert text =~ "fixture-routing/FR-001  a route resolves  (2 scenarios)"
    assert text =~ "fixture-routing/FR-002  a route has a timeout  (1 scenarios)"
    refute text =~ "SHALL"
  end

  @tag subject: "verification/FR-080/S3"
  test "an unknown id fails naming the nearest ids", %{root: root} do
    assert {:error, message} = Show.render(root, "fixture-routing/FR-004")

    assert message ==
             "fixture-routing/FR-004 is in no living spec; nearest: fixture-routing/FR-005, fixture-routing/FR-002, fixture-routing/FR-001"
  end
end
