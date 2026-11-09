defmodule Gatehouse.OpenSpec.TickedWithoutContractTest do
  # protects: a task ticked in a change with no approved contract.yaml fails the check, and an approved or skip_specs change passes (verification/FR-1142)
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.TickedWithoutContract

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @tasks "## 1. A\n\n- [ ] 1.1 Open.\n- [x] 1.2 Done.\n- [x] 1.3 Also done.\n"
  @contract "scenarios: []\n"

  defp tree(root, changes) do
    config(root, proposed_contract: "proposed/contract.yaml")
    for {id, files} <- changes, do: change(root, id, files)
    root
  end

  @tag scenario: "verification/FR-1142/S1"
  test "a ticked task over a proposed contract names the change, the task and the way out", %{
    tmp_dir: root
  } do
    tree(root, %{"a" => %{"tasks.md" => @tasks, "proposed/contract.yaml" => @contract}})

    assert [finding] = TickedWithoutContract.findings(root)
    assert finding.rule == "ticked without a contract"
    assert finding.file == "openspec/changes/a/tasks.md"
    assert finding.line == 4
    assert finding.message =~ "a: 2 tasks are ticked (first 1.2)"
    assert finding.message =~ "no approved contract.yaml"
    assert finding.message =~ "mix gatehouse.openspec.approve a"
    assert Gatehouse.Check.blocking?(TickedWithoutContract)
  end

  @tag scenario: "verification/FR-1142/S1"
  test "a change at work is pointed to its re-approval", %{tmp_dir: root} do
    tree(root, %{
      "a" => %{
        "tasks.md" => @tasks,
        "proposed/contract.yaml" => @contract,
        ".openspec.yaml" => "status: in-progress\n"
      }
    })

    assert [finding] = TickedWithoutContract.findings(root)
    assert finding.message =~ "mix gatehouse.openspec.approve a --reapprove"
  end

  @tag scenario: "verification/FR-1142/S1"
  test "a ticked task with no contract of any kind asks for one", %{tmp_dir: root} do
    tree(root, %{"a" => %{"tasks.md" => "- [x] 1.1 Done.\n"}})

    assert [finding] = TickedWithoutContract.findings(root)
    assert finding.message =~ "a: 1 task is ticked"
    assert finding.message =~ "write a proposed contract"
  end

  @tag scenario: "verification/FR-1142/S2"
  test "an approved contract passes, whatever the status", %{tmp_dir: root} do
    tree(root, %{
      "a" => %{
        "tasks.md" => @tasks,
        "contract.yaml" => @contract,
        ".openspec.yaml" => "status: in-progress\n"
      },
      "b" => %{
        "tasks.md" => @tasks,
        "contract.yaml" => @contract,
        "proposed/contract.yaml" => @contract
      }
    })

    assert TickedWithoutContract.findings(root) == []
  end

  @tag scenario: "verification/FR-1142/S3"
  test "a change with no ticked task, or one that skips specs, passes", %{tmp_dir: root} do
    tree(root, %{
      "open" => %{"tasks.md" => "- [ ] 1.1 Open.\n- [~] 1.2 Under way.\n"},
      "no-tasks" => %{},
      "minimal" => %{
        "tasks.md" => @tasks,
        ".openspec.yaml" => "status: in-progress\nskip_specs: true\n"
      }
    })

    assert TickedWithoutContract.findings(root) == []
  end

  @tag scenario: "verification/FR-1142/S1"
  test "the check is one of the openspec check's steps" do
    assert TickedWithoutContract in Gatehouse.OpenSpec.checks()
  end
end
