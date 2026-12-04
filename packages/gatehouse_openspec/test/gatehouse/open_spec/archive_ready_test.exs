defmodule Gatehouse.OpenSpec.ArchiveReadyTest do
  # protects: verification/FR-1073
  use ExUnit.Case, async: false
  # Sync: node_cwd -- the task finds its root from the working directory.

  import ExUnit.CaptureIO
  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.ArchiveReady

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @living """
  # orders

  ## Requirements

  ### Requirement: `fixture-orders/FR-001` - an order settles

  The order SHALL settle.
  """

  setup %{tmp_dir: root} do
    cwd = File.cwd!()
    File.cd!(root)
    on_exit(fn -> File.cd!(cwd) end)

    config(root, validate: ["true"], tick_requires: ["Fault-injection:"])
    put(root, "openspec/specs/orders/spec.md", @living)
    put(root, "lib/orders.ex", "")
    :ok
  end

  defp delta(verb, title),
    do: "## #{verb} Requirements\n\n### Requirement: #{title}\n\nThe order SHALL settle.\n"

  defp ticked,
    do: "## 1. Work\n\n- [x] 1.1 Settle\n  Fault-injection: lib/orders.ex -- dropped the guard\n"

  defp task(argv), do: capture_io(fn -> Mix.Tasks.Gatehouse.Openspec.ArchiveReady.run(argv) end)

  @tag scenario: "verification/FR-1073/S1"
  test "a change with every task ticked with its notes, that validates and modifies a held title, is ready",
       %{tmp_dir: root} do
    change(root, "settle-orders", %{
      "tasks.md" => ticked(),
      "specs/orders/spec.md" => delta("MODIFIED", "`fixture-orders/FR-001` - an order settles")
    })

    assert task(["settle-orders"]) =~ "settle-orders: ready to archive"
  end

  @tag scenario: "verification/FR-1073/S2"
  test "a modified title another unarchived change adds names that change to archive first", %{
    tmp_dir: root
  } do
    change(root, "a", %{
      "tasks.md" => ticked(),
      "specs/orders/spec.md" => delta("ADDED", "`fixture-orders/FR-002` - an order ships")
    })

    change(root, "b", %{
      "tasks.md" => ticked(),
      "specs/orders/spec.md" => delta("MODIFIED", "`fixture-orders/FR-002` - an order ships")
    })

    error = assert_raise Mix.Error, fn -> task(["b"]) end

    assert error.message =~
             ~s(MODIFIED "`fixture-orders/FR-002` - an order ships" is added by a: archive that change first)

    assert ArchiveReady.reasons(root, "a") == []
  end

  @tag scenario: "verification/FR-1293/S5"
  test "verification/FR-1293/S5 a met but unarchived dependency still holds the archive of what modifies it",
       %{tmp_dir: root} do
    change(root, "a", %{
      "tasks.md" => ticked(),
      "specs/orders/spec.md" => delta("ADDED", "`fixture-orders/FR-002` - an order ships"),
      "scr/001-x.md" => "# SCR-001\n\n## Proposed replacement\n"
    })

    change(root, "b", %{
      "tasks.md" => ticked(),
      "specs/orders/spec.md" => delta("MODIFIED", "`fixture-orders/FR-002` - an order ships")
    })

    put(root, "openspec/changes/b/.openspec.yaml", "status: approved\ndepends_on: [a]\n")

    roadmap = Gatehouse.OpenSpec.Roadmap.build(root)

    assert %{state: :startable, unmet_dependencies: []} =
             Enum.find(roadmap.changes, &(&1.id == "b"))

    assert_raise Mix.Error, ~r/SCR 001-x.md is undecided/, fn -> task(["a"]) end
    error = assert_raise Mix.Error, fn -> task(["b"]) end
    assert error.message =~ "is added by a: archive that change first"

    assert File.dir?(Path.join(root, "openspec/changes/a"))
    assert File.dir?(Path.join(root, "openspec/changes/b"))
  end

  @tag scenario: "verification/FR-1073/S3"
  test "--verify with no grader set fails saying so", %{tmp_dir: root} do
    change(root, "settle-orders", %{"tasks.md" => ticked()})

    error = assert_raise Mix.Error, fn -> task(["settle-orders", "--verify"]) end
    assert error.message =~ "no grader is set"
  end

  defp shipping(root, test_body) do
    change(root, "ship-orders", %{
      "tasks.md" => ticked(),
      "specs/orders/spec.md" => """
      ## ADDED Requirements

      ### Requirement: `fixture-orders/FR-002` - an order ships

      The order SHALL ship.

      #### Scenario: shipped {#fixture-orders/FR-002/S1}
      - **WHEN** an order settles
      - **THEN** it ships
      """
    })

    put(root, "test/orders_test.exs", """
    defmodule OrdersTest do
      use ExUnit.Case, async: true
    #{test_body}
    end
    """)

    put(root, ".gitignore", "_build/\n")
    git_init(root)
    commit(root, "fixture")
  end

  defp status(root) do
    {out, 0} = System.cmd("git", ["status", "--porcelain"], cd: root)
    out
  end

  @tag scenario: "verification/FR-1073/S4"
  test "verification/FR-1073/S4 a scenario named only in a test title holds the archive",
       %{tmp_dir: root} do
    shipping(root, """
      test "fixture-orders/FR-002/S1 an order ships", do: :ok
    """)

    error = assert_raise Mix.Error, fn -> task(["ship-orders"]) end

    assert error.message =~ "after archive:"
    assert error.message =~ "fixture-orders/FR-002/S1 has no test keyed by it"
    assert status(root) == ""
    assert File.dir?(Path.join(root, "openspec/changes/ship-orders"))
  end

  @tag scenario: "verification/FR-1073/S5"
  test "verification/FR-1073/S5 a tree already red does not hold a change whose scenarios are keyed",
       %{tmp_dir: root} do
    put(root, "openspec/specs/orders/spec.md", """
    #{@living}
    #### Scenario: settled {#fixture-orders/FR-001/S1}
    - **WHEN** an order is paid
    - **THEN** it settles
    """)

    shipping(root, """
      @tag scenario: "fixture-orders/FR-002/S1"
      test "an order ships", do: :ok
    """)

    assert task(["ship-orders"]) =~ "ship-orders: ready to archive"
    assert status(root) == ""
  end

  test "each other reason is printed", %{tmp_dir: root} do
    config(root, validate: ["false"], tick_requires: ["Fault-injection:"])

    change(root, "settle-orders", %{
      "tasks.md" => "- [x] 1.1 Settle\n- [ ] 1.2 Ship\n",
      "specs/orders/spec.md" =>
        delta("ADDED", "`fixture-orders/FR-001` - an order settles") <>
          "\n" <> delta("REMOVED", "`fixture-orders/FR-009` - gone"),
      "scr/001-x.md" => "# SCR-001\n\n## Proposed replacement\n"
    })

    reasons = ArchiveReady.reasons(root, "settle-orders")

    assert "1 of 2 tasks in tasks.md are not ticked" in reasons
    assert Enum.any?(reasons, &(&1 =~ "does not validate strictly"))

    assert ~s(ADDED "`fixture-orders/FR-001` - an order settles" is already in the living orders spec) in reasons

    assert ~s(REMOVED "`fixture-orders/FR-009` - gone" is not in the living orders spec) in reasons
    assert "SCR 001-x.md is undecided" in reasons
    assert "tasks.md: task 1.1 is ticked without a `Fault-injection:` line" in reasons
  end

  test "a task in progress is not counted as unticked", %{tmp_dir: root} do
    change(root, "settle-orders", %{"tasks.md" => ticked() <> "- [~] 1.2 Ship\n"})

    refute Enum.any?(ArchiveReady.reasons(root, "settle-orders"), &(&1 =~ "not ticked"))
  end

  test "an indented open sub-task is counted as unticked", %{tmp_dir: root} do
    change(root, "settle-orders", %{"tasks.md" => ticked() <> "  - [ ] Check the log\n"})

    assert "1 of 2 tasks in tasks.md are not ticked" in ArchiveReady.reasons(
             root,
             "settle-orders"
           )
  end

  test "the schema's tracked file holds the tasks", %{tmp_dir: root} do
    put(
      root,
      "openspec/schemas/plain/schema.yaml",
      "name: plain\napply:\n  tracks: checklist.md\n"
    )

    change(root, "settle-orders", %{
      "checklist.md" => ticked(),
      "tasks.md" => "- [ ] 1.1 Never read\n"
    })

    put(root, "openspec/changes/settle-orders/.openspec.yaml", "status: draft\nschema: plain\n")

    assert ArchiveReady.reasons(root, "settle-orders") == []
  end

  test "--verify runs the set grader with the change id", %{tmp_dir: root} do
    config(root, validate: ["true"], archive_ready: [verify: "no.such.task"])
    change(root, "settle-orders", %{"tasks.md" => ticked()})

    assert [reason] = ArchiveReady.reasons(root, "settle-orders", verify: true)
    assert reason =~ "mix no.such.task settle-orders exited 1"
  end
end
