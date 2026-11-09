defmodule Gatehouse.OpenSpec.Promoted.LinkScenariosToTheirTests.ScenarioLinksTest do
  @moduledoc """
  Promoted out of `link-scenarios-to-their-tests` (`testing/FR-016`, `testing/FR-017`): which scenarios a live test links
  and which keys name nothing, read by `Gatehouse.OpenSpec.ScenarioLinks.findings/1` over a
  repo root.
  """
  use ExUnit.Case, async: true
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: root} do
    put(root, "openspec/specs/fixture-routing/spec.md", """
    ## Requirements

    ### Requirement: `fixture-routing/FR-001` — a route resolves

    #### Scenario: a known host resolves {#fixture-routing/FR-001/S1}
    - **WHEN** a known host is asked for
    - **THEN** its app answers

    #### Scenario: an unknown host is refused {#fixture-routing/FR-001/S2}
    - **WHEN** an unknown host is asked for
    - **THEN** nothing answers
    """)

    put(root, "apps/a/lib/router.ex", """
    defmodule A.Router do
      def resolve(host, opts), do: {host, opts}
      def resolve(host), do: host
      defp hidden(x), do: x
    end
    """)

    put(root, "ops/baselines/unlinked_scenarios.baseline", "")

    put(root, ".gatehouse.exs", """
    [
      extensions: [Gatehouse.OpenSpec],
      openspec: [trees: ["apps"], unlinked: "ops/baselines/unlinked_scenarios.baseline"]
    ]
    """)

    %{root: root}
  end

  defp put(root, path, body) do
    path = Path.join(root, path)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp test_file(root, path, keys) do
    tests =
      for {key, i} <- Enum.with_index(keys) do
        "  @tag subject: #{inspect(key)}\n  test \"case #{i}\", do: :ok\n"
      end

    put(
      root,
      path,
      "defmodule T#{System.unique_integer([:positive])}Test do\n  use ExUnit.Case, async: true\n#{tests}end\n"
    )
  end

  defp of(root, check),
    do:
      Enum.filter(Gatehouse.OpenSpec.ScenarioLinks.findings(root), &(&1.rule == to_string(check)))

  @tag subject: "testing/FR-016/S1"
  test "an unlinked scenario missing from the baseline is reported", %{root: root} do
    test_file(root, "apps/a/test/route_test.exs", ["fixture-routing/FR-001/S1"])

    assert [%{message: detail, file: "openspec/specs/fixture-routing/spec.md"}] =
             of(root, :unlinked)

    assert detail =~ "fixture-routing/FR-001/S2"
  end

  @tag subject: "testing/FR-016/S2"
  test "a behaviour suffix links its scenario", %{root: root} do
    test_file(root, "apps/a/test/route_test.exs", [
      "fixture-routing/FR-001/S1/answers-the-app",
      "fixture-routing/FR-001/S2"
    ])

    assert of(root, :unlinked) == []
    assert of(root, :orphan_key) == []
  end

  @tag subject: "testing/FR-016/S3"
  test "a baselined scenario a live test names asks for its row's removal", %{root: root} do
    put(
      root,
      "ops/baselines/unlinked_scenarios.baseline",
      "fixture-routing/FR-001/S1\nfixture-routing/FR-001/S2\nfixture-routing/FR-009/S1\n"
    )

    test_file(root, "apps/a/test/route_test.exs", ["fixture-routing/FR-001/S1"])

    assert [%{message: linked}] = of(root, :baselined_linked)
    assert linked =~ "fixture-routing/FR-001/S1"

    assert [%{message: stale}] = of(root, :stale_row)
    assert stale =~ "fixture-routing/FR-009/S1"

    assert of(root, :unlinked) == []
  end

  @tag subject: "testing/FR-016/S4"
  test "a key naming a scenario no spec holds is reported", %{root: root} do
    test_file(root, "apps/a/test/route_test.exs", [
      "fixture-routing/FR-001/S1",
      "fixture-routing/FR-001/S2",
      "fixture-routing/FR-001/S7/answers"
    ])

    assert [%{file: "apps/a/test/route_test.exs", line: line, message: detail}] =
             of(root, :orphan_key)

    assert is_integer(line) and line > 0
    assert detail =~ "fixture-routing/FR-001/S7"
  end

  @tag subject: "testing/FR-016/S4/key-naming-scenario-active-change-adds"
  test "a key naming a scenario an active change adds is not an orphan", %{root: root} do
    put(root, "openspec/changes/route-more/specs/fixture-routing/spec.md", """
    ## ADDED Requirements

    ### Requirement: `fixture-routing/FR-002` — a route redirects

    #### Scenario: a moved host redirects {#fixture-routing/FR-002/S1}
    - **WHEN** a moved host is asked for
    - **THEN** it redirects
    """)

    test_file(root, "apps/a/test/route_test.exs", [
      "fixture-routing/FR-001/S1",
      "fixture-routing/FR-001/S2",
      "fixture-routing/FR-002/S1"
    ])

    assert of(root, :orphan_key) == []
  end

  @tag subject: "testing/FR-016/S5"
  test "an archived contract test links nothing", %{root: root} do
    test_file(root, "apps/a/test/route_test.exs", ["fixture-routing/FR-001/S1"])

    test_file(root, "openspec/changes/archive/2026-01-01-route/contract/route_test.exs", [
      "fixture-routing/FR-001/S2"
    ])

    assert [%{message: detail}] = of(root, :unlinked)
    assert detail =~ "fixture-routing/FR-001/S2"
  end

  @tag subject: "testing/FR-016/S6"
  test "a list of keys links every scenario in it", %{root: root} do
    put(root, "apps/a/test/route_test.exs", """
    defmodule RouteTest do
      use ExUnit.Case, async: true
      @tag subject: ["fixture-routing/FR-001/S1", "fixture-routing/FR-001/S2"]
      test "resolves and refuses", do: :ok
    end
    """)

    assert of(root, :unlinked) == []

    assert Gatehouse.Tests.SuiteChecks.duplicates(
             Gatehouse.Tests.SuiteChecks.tests(Path.join(root, "apps/a"))
           ) == []
  end

  @tag subject: "testing/FR-017/S1"
  test "a subject naming no module is reported", %{root: root} do
    test_file(root, "apps/a/test/route_test.exs", [
      "fixture-routing/FR-001/S1",
      "fixture-routing/FR-001/S2",
      "A.NoSuchThing/renders-the-pane"
    ])

    assert [%{file: "apps/a/test/route_test.exs", line: line, message: detail}] =
             of(root, :subject)

    assert is_integer(line) and line > 0
    assert detail =~ "A.NoSuchThing"
  end

  @tag subject: "testing/FR-017/S2"
  test "a function subject must exist at its arity and be public", %{root: root} do
    test_file(root, "apps/a/test/route_test.exs", [
      "fixture-routing/FR-001/S1",
      "fixture-routing/FR-001/S2",
      "A.Router.resolve/3/takes-three",
      "A.Router.hidden/hides"
    ])

    details = of(root, :subject) |> Enum.map(& &1.message) |> Enum.sort()
    assert [hidden, resolve] = details
    assert hidden =~ "A.Router.hidden"
    assert resolve =~ "A.Router.resolve/3"
  end

  @tag subject: "testing/FR-017/S3"
  test "module, function and scenario subjects all pass", %{root: root} do
    put(root, "apps/a/test/support/fake.ex", "defmodule A.Fake do\nend\n")

    test_file(root, "apps/a/test/route_test.exs", [
      "fixture-routing/FR-001/S1",
      "fixture-routing/FR-001/S2/refuses",
      "fixture-routing/FR-001/whole-requirement",
      "A.Router/resolves",
      "A.Router#resolves-twice",
      "A.Router.resolve/answers",
      "A.Router.resolve/2/answers-with-opts",
      "A.Fake/stands-in"
    ])

    assert of(root, :subject) == []
    assert of(root, :orphan_key) == []
  end
end
