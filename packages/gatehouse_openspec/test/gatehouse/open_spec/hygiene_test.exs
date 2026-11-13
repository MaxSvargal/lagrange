defmodule Gatehouse.OpenSpec.HygieneTest do
  # protects: verification/FR-1072
  use ExUnit.Case, async: false
  # Sync: node_cwd -- the task finds its root from the working directory.

  import ExUnit.CaptureIO
  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.Hygiene

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: root} do
    cwd = File.cwd!()
    File.cd!(root)
    on_exit(fn -> File.cd!(cwd) end)
    config(root, [])

    File.mkdir_p!(Path.join(root, "openspec/changes"))
    :ok
  end

  defp mint(namespace, count), do: for(n <- 900..(899 + count), do: "#{namespace}/FR-#{n}")
  defp rewrite(text), do: Hygiene.rewrite(text, "fixture-orders", &mint/2)
  defp spec(root, body), do: put(root, "openspec/specs/fixture-orders/spec.md", body)
  defp read_spec(root), do: File.read!(Path.join(root, "openspec/specs/fixture-orders/spec.md"))
  defp task(argv), do: capture_io(fn -> Mix.Tasks.Gatehouse.Openspec.Hygiene.run(argv) end)

  @tag scenario: "verification/FR-1072/S1"
  test "an unanchored scenario takes the next number after the highest anchor, and no other line changes",
       %{tmp_dir: root} do
    spec(root, """
    ### Requirement: `fixture-orders/FR-010` — an order settles

    Body.

    #### Scenario: first {#fixture-orders/FR-010/S1}
    - **WHEN** a

    #### Scenario: added later
    - **WHEN** b

    #### Scenario: third {#fixture-orders/FR-010/S3}
    - **WHEN** c
    """)

    task([])

    assert read_spec(root) == """
           ### Requirement: `fixture-orders/FR-010` — an order settles

           Body.

           #### Scenario: first {#fixture-orders/FR-010/S1}
           - **WHEN** a

           #### Scenario: added later {#fixture-orders/FR-010/S4}
           - **WHEN** b

           #### Scenario: third {#fixture-orders/FR-010/S3}
           - **WHEN** c
           """
  end

  @tag scenario: "verification/FR-1072/S2"
  test "--check fails naming a requirement heading with no id, and the file is unchanged", %{
    tmp_dir: root
  } do
    original = """
    ### Requirement: `fixture-orders/FR-001` — an order settles

    ### Requirement: A sweep reaps a stale order

    #### Scenario: reaped
    - **WHEN** a
    """

    spec(root, original)

    error = assert_raise Mix.Error, fn -> task(["--check"]) end

    assert error.message =~
             "openspec/specs/fixture-orders/spec.md:3: hygiene: a requirement heading with no id"

    assert error.message =~
             "openspec/specs/fixture-orders/spec.md:5: hygiene: a scenario heading with no anchor"

    assert read_spec(root) == original
  end

  @tag scenario: "verification/FR-1072/S3"
  test "a requirement with six normative sentences is named and the task passes", %{tmp_dir: root} do
    body = Enum.map_join(1..6, " ", &"The order SHALL settle case #{&1}.")

    spec(
      root,
      "### Requirement: `fixture-orders/FR-001` — an order settles\n\n#{body}\n\n#### Scenario: s {#fixture-orders/FR-001/S1}\n- **WHEN** a\n"
    )

    assert task(["--check"]) =~ "fixture-orders/FR-001 states 6 normative sentences"
  end

  test "a requirement with no id takes the spec's namespace from IdNext before its scenarios are anchored",
       %{tmp_dir: root} do
    spec(root, """
    ### Requirement: `fixture-orders/FR-002` — an order settles

    ### Requirement: A sweep reaps a stale order

    #### Scenario: reaped
    - **WHEN** a

    ### Requirement: An order with no scenario keeps no id

    ```
    #### Scenario: inside a fence
    ```
    """)

    git_init(root)
    commit(root, "seed")

    task([])

    assert read_spec(root) =~
             "### Requirement: `fixture-orders/FR-003` — A sweep reaps a stale order"

    assert read_spec(root) =~ "#### Scenario: reaped {#fixture-orders/FR-003/S1}"
    assert read_spec(root) =~ "### Requirement: An order with no scenario keeps no id\n"
    assert read_spec(root) =~ "#### Scenario: inside a fence\n"
    assert Hygiene.findings(root) == []
  end

  test "a second rewrite changes nothing" do
    once = rewrite("### Requirement: A sweep reaps\n\n#### Scenario: reaped\n- **WHEN** a\n")

    assert once =~ "`fixture-orders/FR-900`"
    assert rewrite(once) == once
  end

  test "five normative sentences are not a split candidate" do
    body = Enum.map_join(1..5, " ", &"The order SHALL settle case #{&1}.")

    assert Hygiene.split_candidates("### Requirement: `fixture-orders/FR-001` — x\n\n#{body}\n") ==
             []
  end
end
