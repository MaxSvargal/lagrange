defmodule Gatehouse.OpenSpec.ScenarioLinksTest do
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture, only: [put: 3, config: 2]

  alias Gatehouse.OpenSpec.ScenarioLinks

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

    put(root, "unlinked.baseline", "")
    %{root: root}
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
    do: Enum.filter(ScenarioLinks.findings(root), &(&1.rule == Atom.to_string(check)))

  @tag subject: "testing/FR-016/S1"
  test "an unlinked scenario missing from the baseline is reported", %{root: root} do
    test_file(root, "apps/a/test/route_test.exs", ["fixture-routing/FR-001/S1"])

    assert [%{message: detail, file: "openspec/specs/fixture-routing/spec.md"}] =
             of(root, :unlinked)

    assert detail =~ "fixture-routing/FR-001/S2"
  end

  @tag scenario: "testing/FR-943/S3"
  test "testing/FR-943/S3 deleting the last test keying a living scenario fails naming it",
       %{root: root} do
    test_file(root, "apps/a/test/route_test.exs", ["fixture-routing/FR-001/S1"])
    test_file(root, "apps/a/test/refuse_test.exs", ["fixture-routing/FR-001/S2"])
    assert of(root, :unlinked) == []

    File.rm!(Path.join(root, "apps/a/test/refuse_test.exs"))

    assert [%{message: "fixture-routing/FR-001/S2 has no test keyed by it"}] =
             of(root, :unlinked)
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
      "unlinked.baseline",
      "fixture-routing/FR-001/S1\nfixture-routing/FR-001/S2\nfixture-routing/FR-009/S1\n"
    )

    test_file(root, "apps/a/test/route_test.exs", ["fixture-routing/FR-001/S1"])

    assert [%{message: linked}] = of(root, :baselined_linked)
    assert linked =~ "fixture-routing/FR-001/S1"

    assert [%{message: stale}] = of(root, :stale_row)
    assert stale =~ "fixture-routing/FR-009/S1"

    assert of(root, :unlinked) == []
  end

  # An unlinked row is a debt row (`testing/FR-929`): its tail is the
  # debt check's, and the row stays its scenario id.
  # The ids are ones the platform's own specs hold, so citing them here
  # adds no unheld citation (`testing/FR-298`).
  test "a baseline row's owner and end date leave its scenario id", %{root: root} do
    File.rm!(Path.join(root, "openspec/specs/fixture-routing/spec.md"))

    put(root, "openspec/specs/testing/spec.md", """
    ## Requirements

    ### Requirement: `testing/FR-929` - allowed debt has an owner and an end

    #### Scenario: a row past its date {#testing/FR-929/S1}
    - **WHEN** a row is past its date
    - **THEN** it fails

    #### Scenario: a row without an owner {#testing/FR-929/S2}
    - **WHEN** a row names no owner
    - **THEN** it fails
    """)

    put(
      root,
      "unlinked.baseline",
      "testing/FR-929/S2  # owner: @ana until: 2099-01-01\n" <>
        "testing/FR-930/S1  # owner: @ana until: 2099-01-01\n"
    )

    test_file(root, "apps/a/test/debt_test.exs", ["testing/FR-929/S1"])

    assert of(root, :unlinked) == []
    assert [%{message: stale}] = of(root, :stale_row)
    assert stale =~ "testing/FR-930/S1"
    refute stale =~ "owner"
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

  @tag subject: "testing/FR-12288/S1"
  test "an unlinked scenario names the interpolated tag that begins as its id", %{root: root} do
    put(root, "apps/a/test/route_test.exs", """
    defmodule RouteTest do
      use ExUnit.Case, async: true

      for n <- ["S1"] do
        @tag scenario: "fixture-routing/FR-001/\#{n}"
        test "case \#{n}", do: :ok
      end

      for n <- ["1"] do
        @tag scenario: "fixture-routing/FR-00\#{n}/S1"
        test "wider \#{n}", do: :ok

        @tag scenario: "other/\#{n}"
        test "other \#{n}", do: :ok
      end
    end
    """)

    assert [s1, _s2] = root |> of(:unlinked) |> Enum.map(& &1.message)

    assert s1 ==
             "fixture-routing/FR-001/S1 has no test keyed by it; apps/a/test/route_test.exs:6 " <>
               ~S|holds the interpolated tag `fixture-routing/FR-001/#{...}`, which this check | <>
               "does not evaluate: write the full id as a literal"
  end

  @tag subject: "testing/FR-016/S7"
  test "a tag key given twice at one level is refused with its line and the list form", %{
    root: root
  } do
    put(root, "apps/a/test/route_test.exs", """
    defmodule RouteTest do
      use ExUnit.Case, async: true
      @moduletag tmp_dir: true
      @moduletag subject: "A.Router"
      @tag subject: "fixture-routing/FR-001/S1"
      @tag criterion: "a"
      @tag subject: ["fixture-routing/FR-001/S2"], criterion: "b"
      test "resolves", do: :ok

      @tag subject: "A.Router"
      for name <- ["x"] do
        test "case \#{name}", do: :ok
      end

      @tag subject: "A.Router"
      test "one key at each level", do: :ok
    end
    """)

    file = "apps/a/test/route_test.exs"

    assert [
             %{file: ^file, line: 7, message: criterion},
             %{file: ^file, line: 7, message: subject}
           ] = root |> of(:doubled_tag) |> Enum.sort_by(& &1.message)

    assert criterion =~ ~s|write one `@tag criterion: ["a", "b"]`|

    assert subject =~
             ~s|`@tag subject: ["fixture-routing/FR-001/S1", "fixture-routing/FR-001/S2"]`|

    assert [%{message: lost}] = of(root, :unlinked)
    assert lost =~ "fixture-routing/FR-001/S1"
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

  test "a single project is its own tree", %{tmp_dir: root} do
    config(root, trees: ["."], unlinked: nil)
    put(root, "lib/router.ex", "defmodule A.Router do\n  def resolve(host), do: host\nend\n")

    test_file(root, "test/route_test.exs", [
      "fixture-routing/FR-001/S1",
      "A.Router.resolve/1/answers"
    ])

    assert [%{file: "openspec/specs/fixture-routing/spec.md", message: message}] =
             ScenarioLinks.findings(root)

    assert message =~ "fixture-routing/FR-001/S2"
  end

  test "a diff touching no spec, test or source runs nothing", %{tmp_dir: root} do
    assert ScenarioLinks.for_diff(root, ["README.md"]) == []
    assert [_, _] = ScenarioLinks.for_diff(root, ["apps/a/test/route_test.exs"])
    assert [_, _] = ScenarioLinks.for_diff(root, ["unlinked.baseline"])
    assert [_, _] = ScenarioLinks.for_diff(root, ["apps/a/lib/router.ex"])
  end

  test "a key may name an upstream project's scenario, and a subject its module", %{root: root} do
    upstream = Path.join(root, "upstream")
    config(upstream, trees: ["packages"], source_dirs: ["lib"])

    put(upstream, "openspec/specs/fixture-kernel/spec.md", """
    ### Requirement: `fixture-kernel/FR-001` — a kernel boots

    #### Scenario: it boots {#fixture-kernel/FR-001/S1}
    - **WHEN** it starts
    - **THEN** it runs
    """)

    put(upstream, "packages/k/lib/kernel.ex", "defmodule K.Kernel do\n  def boot, do: :ok\nend\n")
    put(upstream, "packages/k/test/.keep", "")

    test_file(root, "apps/a/test/route_test.exs", [
      "fixture-routing/FR-001/S1",
      "fixture-routing/FR-001/S2",
      "fixture-kernel/FR-001/S1/boots",
      "K.Kernel.boot/0"
    ])

    assert [_, _] = of(root, :orphan_key) ++ of(root, :subject)

    config(root,
      trees: ["apps"],
      source_dirs: ["lib", "test/support"],
      unlinked: "unlinked.baseline",
      upstream: ["upstream"]
    )

    assert of(root, :orphan_key) == []
    assert of(root, :subject) == []
    assert of(root, :unlinked) == []
  end

  # guards: the listing of active deltas leaves out the archive and nothing else (gates/FR-028)
  test "a change whose name starts with archive holds its requirements", %{root: root} do
    for {dir, id} <- [{"archive-the-logs", "FR-007"}, {"archive/2026-01-01-done", "FR-008"}] do
      put(root, "openspec/changes/#{dir}/specs/fixture-routing/spec.md", """
      ## ADDED Requirements

      ### Requirement: `fixture-routing/#{id}` - a log is kept
      """)
    end

    held = ScenarioLinks.requirements(root)
    assert MapSet.member?(held, "fixture-routing/FR-007")
    refute MapSet.member?(held, "fixture-routing/FR-008")
  end
end
