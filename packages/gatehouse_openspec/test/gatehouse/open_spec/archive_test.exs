defmodule Gatehouse.OpenSpec.ArchiveTest do
  # protects: verification/FR-1301 one command archives a change and its lock
  use ExUnit.Case, async: false
  # Sync: node_cwd -- the task finds its root from the working directory.

  import ExUnit.CaptureIO
  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.{ArchivedScenarios, ObligationLock}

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

  defp contract!(root, live) do
    change(root, "ship-orders", %{
      "proposal.md" => @proposal,
      "tasks.md" => "## 1. Work\n\n- [x] 1.1 Ship\n",
      "specs/orders/spec.md" => delta("ADDED", "fixture-orders/FR-002", "an order ships"),
      "contract.yaml" => """
      status: approved
      scenarios:
        - id: fixture-orders/FR-002/S1
          test: contract/ship_test.exs
        - id: fixture-orders/FR-001/S1
          test: contract/settle_test.exs
      """,
      "contract/ship_test.exs" => "defmodule Contract.ShipTest do\nend\n",
      "contract/settle_test.exs" => "defmodule Contract.SettleTest do\nend\n",
      "contract/support.exs" => "[]\n"
    })

    for {file, id} <- live do
      put(root, "apps/shop/test/#{file}", """
      defmodule Shop.#{Macro.camelize(Path.rootname(file))} do
        use ExUnit.Case, async: true

        @tag scenario: "#{id}"
        test "graded", do: assert(true)
      end
      """)
    end

    git_init(root)
    commit(root, "base")
  end

  defp archived_change(root) do
    [dir] = Path.wildcard(Path.join(root, "openspec/changes/archive/*-ship-orders"))
    Path.basename(dir)
  end

  @tag subject: "testing/FR-080/S7"
  test "an archive writes the row of each contract test and drops contract/", %{tmp_dir: root} do
    config(root, lock: @lock, trees: ["apps"])
    kept = "2020-01-01-a\tcontract/a_test.exs\tapps/shop/test/ship_test.exs"
    put(root, "openspec/promoted.tsv", "# change\ttest\tlive\n#{kept}\n")
    put(root, "openspec/changes/archive/2020-01-01-a/proposal.md", @proposal)

    contract!(root, [
      {"ship_test.exs", "fixture-orders/FR-002/S1"},
      {"settle_test.exs", "fixture-orders/FR-001/S1/settles"}
    ])

    task("ship-orders")
    dir = archived_change(root)

    assert File.read!(Path.join(root, "openspec/promoted.tsv")) ==
             "# change\ttest\tlive\n#{kept}\n" <>
               "#{dir}\tcontract/settle_test.exs\tapps/shop/test/settle_test.exs\n" <>
               "#{dir}\tcontract/ship_test.exs\tapps/shop/test/ship_test.exs\n"

    refute File.exists?(Path.join(root, "openspec/changes/archive/#{dir}/contract"))
    assert File.exists?(Path.join(root, "openspec/changes/archive/#{dir}/contract.yaml"))
    assert ArchivedScenarios.findings(root) == []
  end

  @tag subject: "testing/FR-080/S8"
  test "a contract test no live test grades refuses the archive", %{tmp_dir: root} do
    config(root, lock: @lock, trees: ["apps"])
    contract!(root, [{"ship_test.exs", "fixture-orders/FR-002/S1"}])

    error = assert_raise Mix.Error, fn -> task("ship-orders") end

    assert error.message =~ "contract/settle_test.exs (fixture-orders/FR-001/S1)"
    refute error.message =~ "contract/ship_test.exs"
    assert {"", 0} = System.cmd("git", ["status", "--porcelain"], cd: root)

    put(
      root,
      "openspec/promoted.tsv",
      "2020-01-01-ship-orders\tcontract/settle_test.exs\tapps/shop/test/gone_test.exs\n"
    )

    error = assert_raise Mix.Error, fn -> task("ship-orders") end
    assert error.message =~ "contract/settle_test.exs"
  end

  @tag subject: "testing/FR-080/an-archive-keeps-a-row-written-by-hand"
  test "a row written before the archive keeps its live test under the archive's name", %{
    tmp_dir: root
  } do
    config(root, lock: @lock, trees: ["apps"])

    put(
      root,
      "openspec/promoted.tsv",
      "2020-01-01-ship-orders\tcontract/settle_test.exs\tapps/shop/test/ship_test.exs\n"
    )

    contract!(root, [{"ship_test.exs", "fixture-orders/FR-002/S1"}])
    task("ship-orders")
    dir = archived_change(root)

    assert File.read!(Path.join(root, "openspec/promoted.tsv")) ==
             "#{dir}\tcontract/settle_test.exs\tapps/shop/test/ship_test.exs\n" <>
               "#{dir}\tcontract/ship_test.exs\tapps/shop/test/ship_test.exs\n"

    assert ArchivedScenarios.findings(root) == []
  end
end
