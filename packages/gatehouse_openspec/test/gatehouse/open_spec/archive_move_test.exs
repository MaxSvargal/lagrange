defmodule Gatehouse.OpenSpec.ArchiveMoveTest do
  # protects: verification/FR-9155 the readonly step passes what an archive wrote
  # protects: verification/FR-12277 the readonly step judges a path commit by commit
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.Archive
  alias Gatehouse.Readonly

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @spec_path "openspec/specs/orders/spec.md"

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

  @delta """
  ## ADDED Requirements

  ### Requirement: `fixture-orders/FR-002` - an order ships

  The order SHALL ship.

  #### Scenario: shipped {#fixture-orders/FR-002/S1}
  - **WHEN** an order settles
  - **THEN** it ships
  """

  defp repo!(root, readonly, files, added \\ %{}) do
    put(
      root,
      ".gatehouse.exs",
      inspect(extensions: [Gatehouse.OpenSpec], openspec: [], readonly: readonly)
    )

    put(root, @spec_path, @living)
    put(root, "openspec/changes/archive/.keep", "")
    put(root, "openspec/changes/c/.openspec.yaml", "status: approved\n")
    put(root, "openspec/changes/c/proposal.md", "## Why\n\nShip.\n\n## What Changes\n\n- Ship.\n")
    put(root, "openspec/changes/c/tasks.md", "## 1. Work\n\n- [ ] 1.1 Ship\n")
    for {path, body} <- files, do: put(root, "openspec/changes/c/#{path}", body)
    git_init(root)
    commit(root, "base")
    git(root, ~w(checkout -q -b work))
    put(root, "openspec/changes/c/tasks.md", "## 1. Work\n\n- [x] 1.1 Ship\n")
    for {path, body} <- added, do: put(root, "openspec/changes/c/#{path}", body)
    commit(root, "tick")
    :ok = Archive.run(root, "c")
    [dir] = File.ls!(Path.join(root, "openspec/changes/archive")) -- [".keep", "INDEX.tsv"]
    "openspec/changes/archive/" <> dir
  end

  defp readonly(root), do: Readonly.run(root, base: "main", actor: :agent)

  @contract [
    "openspec/changes/*/contract.yaml",
    "openspec/changes/archive/*/contract/**"
  ]

  @contract_files %{
    "contract.yaml" => "status: approved\nscenarios: []\n",
    "contract/c_test.exs" => "defmodule CTest do\nend\n"
  }

  @tag scenario: "verification/FR-9155/S1"
  test "a pure move of a change into the archive passes", %{tmp_dir: root} do
    repo!(root, @contract, @contract_files)
    commit(root, "c: archive")

    assert readonly(root) == :ok
  end

  @tag subject: "verification/FR-9155/a-promoted-contract-test"
  test "a contract test the archive promoted passes, its file gone", %{tmp_dir: root} do
    put(root, "live_test.exs", "defmodule LiveTest do\nend\n")
    put(root, "openspec/promoted.tsv", "2020-01-01-c\tcontract/c_test.exs\tlive_test.exs\n")

    dir =
      repo!(root, @contract ++ ["openspec/changes/*/contract/**", "openspec/specs/**"], %{
        "contract.yaml" =>
          "status: approved\nscenarios:\n  - id: fixture-orders/FR-002/S1\n    test: contract/c_test.exs\n",
        "contract/c_test.exs" => "defmodule CTest do\nend\n",
        "specs/orders/spec.md" => @delta
      })

    refute File.exists?(Path.join(root, "#{dir}/contract"))
    assert readonly(root) == :ok
    commit(root, "c: archive")
    assert readonly(root) == :ok
  end

  @tag scenario: "verification/FR-9155/S2"
  test "a contract file edited in the move blocks", %{tmp_dir: root} do
    dir = repo!(root, @contract, @contract_files)
    put(root, "#{dir}/contract/c_test.exs", "defmodule CTest do\n  @moduletag :skip\nend\n")
    commit(root, "c: archive")

    assert {:error, text} = readonly(root)
    assert text =~ "#{dir}/contract/c_test.exs: added"
    refute text =~ "contract.yaml"
  end

  @tag scenario: "verification/FR-9155/S3"
  test "specs synced by the archive tool pass", %{tmp_dir: root} do
    repo!(
      root,
      @contract ++ ["openspec/specs/**"],
      Map.put(@contract_files, "specs/orders/spec.md", @delta)
    )

    commit(root, "c: archive")

    assert File.read!(Path.join(root, @spec_path)) =~ "fixture-orders/FR-002"

    said = ExUnit.CaptureIO.capture_io(fn -> assert readonly(root) == :ok end)
    assert said =~ "replaying the archive of c, 1 of 1"
  end

  @tag scenario: "verification/FR-9155/S3"
  test "an archive staged for its commit passes, and a spec edit staged beside it blocks",
       %{tmp_dir: root} do
    repo!(
      root,
      @contract ++ ["openspec/specs/**"],
      Map.put(@contract_files, "specs/orders/spec.md", @delta)
    )

    git(root, ~w(add -A))
    assert readonly(root) == :ok

    put(root, "openspec/specs/other/spec.md", @living)
    git(root, ~w(add -A))
    assert {:error, text} = readonly(root)
    assert text =~ "openspec/specs/other/spec.md: added"
    refute text =~ @spec_path
  end

  @tag scenario: "verification/FR-9155/S4"
  test "a spec edit the archive did not write blocks", %{tmp_dir: root} do
    repo!(
      root,
      @contract ++ ["openspec/specs/**"],
      Map.put(@contract_files, "specs/orders/spec.md", @delta)
    )

    synced = File.read!(Path.join(root, @spec_path))

    put(
      root,
      @spec_path,
      String.replace(synced, "The order SHALL settle.", "The order MAY settle.")
    )

    commit(root, "c: archive")

    assert {:error, text} = readonly(root)
    assert text =~ "#{@spec_path}: modified"
    refute text =~ "contract"
  end

  @branch_test %{"contract/c_test.exs" => "defmodule CTest do\nend\n"}

  @tag scenario: "verification/FR-9202/S1"
  test "an archive commit of files the branch added passes", %{tmp_dir: root} do
    repo!(
      root,
      @contract ++ ["openspec/specs/**"],
      Map.put(@contract_files, "specs/orders/spec.md", @delta)
      |> Map.delete("contract/c_test.exs"),
      @branch_test
    )

    commit(root, "c: archive")

    assert readonly(root) == :ok
  end

  @tag scenario: "verification/FR-9202/S1"
  test "an archive that adds a capability's spec passes, staged and committed", %{tmp_dir: root} do
    files =
      @contract_files
      |> Map.delete("contract/c_test.exs")
      |> Map.put("specs/orders/spec.md", @delta)
      |> Map.put("specs/contracts/spec.md", String.replace(@delta, "orders", "contracts"))

    repo!(root, @contract ++ ["openspec/specs/**"], files, @branch_test)

    assert File.exists?(Path.join(root, "openspec/specs/contracts/spec.md"))
    git(root, ~w(add -A))
    assert readonly(root) == :ok
    commit(root, "c: archive")
    assert readonly(root) == :ok
  end

  @tag scenario: "verification/FR-9202/S2"
  test "an edit in or after the archive commit still blocks", %{tmp_dir: root} do
    files = Map.delete(@contract_files, "contract/c_test.exs")
    dir = repo!(root, @contract, files, @branch_test)
    edited = "defmodule CTest do\n  @moduletag :skip\nend\n"
    put(root, "#{dir}/contract/c_test.exs", edited)
    git(root, ~w(add -A))

    assert {:error, text} = readonly(root)
    assert text =~ "#{dir}/contract/c_test.exs: added"

    commit(root, "c: archive")

    assert {:error, text} = readonly(root)
    assert text =~ "#{dir}/contract/c_test.exs: added"

    git(root, ~w(reset -q --hard HEAD~1))
    dir = repo_archive!(root)
    commit(root, "c: archive")
    put(root, "#{dir}/contract/c_test.exs", edited)
    commit(root, "edit after the archive")

    assert {:error, text} = readonly(root)
    assert text =~ "#{dir}/contract/c_test.exs: added"
  end

  @contract_path "openspec/changes/c/contract.yaml"
  @person "\n\nApproved-By: person\nApproval-Rule: by-name\nPerson: P <p@example.com>"

  # A branch that changes the contract of c, approved on main, then archives c.
  defp amended!(root, message, author) do
    repo!(root, @contract ++ ["openspec/specs/**"], %{
      "contract.yaml" => @contract_files["contract.yaml"],
      "specs/orders/spec.md" => @delta
    })

    git(root, ~w(checkout -q -f main))
    git(root, ~w(clean -fdq))

    config = [
      extensions: [Gatehouse.OpenSpec],
      openspec: [],
      persons: ["p@example.com"],
      readonly: @contract ++ ["openspec/specs/**"]
    ]

    put(root, ".gatehouse.exs", inspect(config))
    commit(root, "list the person")
    git(root, ~w(checkout -q -B work))
    put(root, @contract_path, "status: approved\nscenarios: []\nnote: amended\n")
    git(root, ~w(add -A))
    git(root, ["commit", "-q", "--author=#{author}", "-m", message])
    put(root, "openspec/changes/c/tasks.md", "## 1. Work\n\n- [x] 1.1 Ship\n")
    commit(root, "tick")
    repo_archive!(root)
    commit(root, "c: archive")
  end

  @tag scenario: "verification/FR-12277/S1"
  test "an archive after a person's approval passes", %{tmp_dir: root} do
    amended!(root, "Approve c" <> @person, "P <p@example.com>")

    assert readonly(root) == :ok
  end

  @tag scenario: "verification/FR-12277/S2"
  test "an agent's commit before the archive is still refused", %{tmp_dir: root} do
    amended!(root, "Amend c", "A <a@example.com>")

    assert {:error, text} = readonly(root)
    assert text =~ "#{@contract_path}: deleted"
  end

  @tag scenario: "verification/FR-12277/S3"
  test "two archives that write one spec pass", %{tmp_dir: root} do
    repo!(root, ["openspec/specs/**"], %{"specs/orders/spec.md" => @delta})
    commit(root, "c: archive")

    put(root, "openspec/changes/d/.openspec.yaml", "status: approved\n")

    put(
      root,
      "openspec/changes/d/proposal.md",
      "## Why\n\nRefund.\n\n## What Changes\n\n- Refund.\n"
    )

    put(root, "openspec/changes/d/tasks.md", "## 1. Work\n\n- [x] 1.1 Refund\n")

    put(
      root,
      "openspec/changes/d/specs/orders/spec.md",
      String.replace(@delta, "FR-002", "FR-003")
    )

    commit(root, "open d")
    :ok = Archive.run(root, "d")
    commit(root, "d: archive")

    assert File.read!(Path.join(root, @spec_path)) =~ "FR-003"
    assert readonly(root) == :ok
  end

  defp repo_archive!(root) do
    :ok = Archive.run(root, "c")
    [dir] = File.ls!(Path.join(root, "openspec/changes/archive")) -- [".keep", "INDEX.tsv"]
    "openspec/changes/archive/" <> dir
  end
end
