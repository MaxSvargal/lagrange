defmodule Gatehouse.OpenSpec.LocksTest do
  # protects: a change's shape and write locks are derived from its contract, and a shape lock beside an unordered write lock is a conflict (verification/FR-1025, verification/FR-1032)
  use ExUnit.Case, async: false
  # Sync: node_cwd -- the locks task finds its root from the working directory.

  import ExUnit.CaptureIO
  import Gatehouse.OpenSpec.TreeFixture, only: [put: 3, config: 2]

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: root} do
    cwd = File.cwd!()
    File.cd!(root)
    on_exit(fn -> File.cd!(cwd) end)
    config(root, [])
    %{root: root}
  end

  defp open(root, id, yaml, contract) do
    put(root, "openspec/changes/#{id}/.openspec.yaml", yaml)
    put(root, "openspec/changes/#{id}/contract.yaml", contract)
  end

  defp locks(argv), do: capture_io(fn -> Mix.Task.rerun("gatehouse.openspec.locks", argv) end)

  defp json(argv), do: JSON.decode!(locks(argv ++ ["--json"]))

  @reshape """
  status: draft
  resources:
    - module: App.Stock.Movement
      operation: modified
      attributes:
        - {name: lot_id, type: uuid, allow_nil?: true}
  scenarios: []
  """

  @tag scenario: "verification/FR-1025/S1"
  test "verification/FR-1025/S1 a modified resource takes a shape lock, an added one none",
       %{root: root} do
    open(root, "lots", "status: approved\n", """
    status: draft
    resources:
      - module: App.Stock.Item
        operation: modified
        attributes:
          - {name: tracks_lots, type: boolean, allow_nil?: false}
      - module: App.Stock.Lot
        operation: added
    scenarios: []
    """)

    open(root, "other", "status: approved\n", @reshape)

    assert %{"locks" => [lock]} = json(["lots"])

    assert lock == %{
             "change" => "lots",
             "resource" => "App.Stock.Item",
             "kind" => "shape",
             "why" => "modified"
           }

    text = locks(["lots"])
    assert text =~ "shape  lots  App.Stock.Item"
    refute text =~ "App.Stock.Lot"
    refute text =~ "other"
  end

  @repost """
  status: draft
  resources: []
  writes:
    - module: App.Stock.Movement
      reason: reposts each receipt with its lot
  scenarios: []
  """

  @tag scenario: "verification/FR-1032/S1"
  test "verification/FR-1032/S1 a repost beside a reshape is one conflict", %{root: root} do
    open(root, "A", "status: approved\n", @reshape)
    open(root, "B", "status: approved\n", @repost)

    assert %{"locks" => locks, "conflicts" => conflicts} = json([])

    assert Enum.sort_by(locks, & &1["change"]) == [
             %{
               "change" => "A",
               "resource" => "App.Stock.Movement",
               "kind" => "shape",
               "why" => "modified"
             },
             %{
               "change" => "B",
               "resource" => "App.Stock.Movement",
               "kind" => "write",
               "why" => "reposts each receipt with its lot"
             }
           ]

    assert conflicts == [%{"changes" => ["A", "B"], "resource" => "App.Stock.Movement"}]

    text = locks([])
    assert text =~ "write  B  App.Stock.Movement  (reposts each receipt with its lot)"
    assert text =~ "conflict  A  B  App.Stock.Movement"
  end

  @tag scenario: "verification/FR-1032/S2"
  test "verification/FR-1032/S2 ordered changes do not conflict", %{root: root} do
    open(root, "A", "status: approved\n", @reshape)
    open(root, "B", "status: approved\ndepends_on: [A]\n", @repost)

    assert %{"locks" => [_, _], "conflicts" => []} = json([])
  end

  @tag scenario: "verification/FR-1032/S3"
  test "verification/FR-1032/S3 two writers share", %{root: root} do
    open(root, "A", "status: approved\n", @repost)
    open(root, "B", "status: approved\n", @repost)

    assert %{"locks" => locks, "conflicts" => []} = json([])
    assert Enum.map(locks, & &1["kind"]) == ["write", "write"]
    refute locks([]) =~ "conflict"
  end

  test "an unknown change is refused", %{root: root} do
    open(root, "A", "status: approved\n", @reshape)

    assert_raise Mix.Error, ~r/no open change named nope/, fn -> locks(["nope"]) end
  end
end
