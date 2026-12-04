defmodule Gatehouse.OpenSpec.ArchiveTest do
  # protects: verification/FR-1301 one command archives a change and its lock
  use ExUnit.Case, async: false
  # Sync: node_cwd -- the task finds its root from the working directory.

  import ExUnit.CaptureIO
  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.ObligationLock

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @lock "openspec/specs/obligations.lock"
  @proposal "## Why\n\nOrders need to ship.\n\n## What Changes\n\n- Ship an order.\n"

  @living """
  # orders

  ## Purpose

  Orders settle and ship.

  ## Requirements

  ### Requirement: `fixture-orders/FR-001` - an order settles

  The order SHALL settle.

  #### Scenario: settled {#fixture-orders/FR-001/S1}
  - **WHEN** an order is paid
  - **THEN** it settles
  """

  setup %{tmp_dir: root} do
    cwd = File.cwd!()
    File.cd!(root)
    on_exit(fn -> File.cd!(cwd) end)

    config(root, lock: @lock)
    put(root, "openspec/specs/orders/spec.md", @living)
    put(root, "openspec/changes/archive/.keep", "")
    put(root, @lock, "")
    ObligationLock.write(root)
    :ok
  end

  defp delta(verb, id, title) do
    """
    ## #{verb} Requirements

    ### Requirement: `#{id}` - #{title}

    The order SHALL ship.

    #### Scenario: shipped {##{id}/S1}
    - **WHEN** an order settles
    - **THEN** it ships
    """
  end

  defp task(change),
    do: capture_io(fn -> Mix.Tasks.Gatehouse.Openspec.Archive.run([change]) end)

  @tag scenario: "verification/FR-1301/S1"
  test "verification/FR-1301/S1 the lock follows the archive", %{tmp_dir: root} do
    change(root, "ship-orders", %{
      "proposal.md" => @proposal,
      "tasks.md" => "## 1. Work\n\n- [x] 1.1 Ship\n",
      "specs/orders/spec.md" => delta("ADDED", "fixture-orders/FR-002", "an order ships")
    })

    assert task("ship-orders") =~ "ship-orders: archived"

    assert File.read!(Path.join(root, "openspec/specs/orders/spec.md")) =~
             "`fixture-orders/FR-002`"

    assert File.read!(Path.join(root, @lock)) =~ "fixture-orders/FR-002"
    assert ObligationLock.findings(root) == []
    assert File.read!(Path.join(root, "openspec/changes/archive/INDEX.tsv")) =~ "\tship-orders\t"
  end

  @tag scenario: "verification/FR-1301/S2"
  test "verification/FR-1301/S2 a refused archive leaves the lock unchanged", %{
    tmp_dir: root
  } do
    change(root, "ship-orders", %{
      "proposal.md" => @proposal,
      "tasks.md" => "## 1. Work\n\n- [x] 1.1 Ship\n",
      "specs/orders/spec.md" => delta("MODIFIED", "fixture-orders/FR-009", "an order ships")
    })

    lock = File.read!(Path.join(root, @lock))

    error = assert_raise Mix.Error, fn -> task("ship-orders") end

    assert error.message =~ "openspec archive ship-orders exited"
    assert File.read!(Path.join(root, @lock)) == lock
    assert File.dir?(Path.join(root, "openspec/changes/ship-orders"))
  end
end
