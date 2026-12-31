# protects: verification/FR-1271 a change's metadata holds only known keys and sound hold values
defmodule Gatehouse.OpenSpec.MetadataKeysTest do
  use ExUnit.Case, async: true

  alias Gatehouse.OpenSpec.{Metadata, Status, Tree}

  defp change(id, yaml, tasks \\ "- [ ] 1.1 One\n") do
    {:ok, metadata} = Metadata.parse(yaml)

    %{
      id: id,
      yaml_path: "openspec/changes/#{id}/.openspec.yaml",
      yaml: yaml,
      metadata: metadata,
      metadata_error: nil,
      tasks_path: "openspec/changes/#{id}/tasks.md",
      tasks: tasks
    }
  end

  defp metadata_findings(changes, settings \\ []) do
    tree = %Tree{changes: changes}

    tree
    |> Status.tree_findings(Gatehouse.OpenSpec.validate(settings))
    |> Enum.filter(&(&1.rule == "change metadata"))
  end

  @tag scenario: "verification/FR-1271/S1"
  test "verification/FR-1271/S1 a misspelled hold names the key, the change and hold" do
    assert [finding] =
             metadata_findings([change("c", "status: approved\nhlod: owner review\n")])

    assert finding.file == "openspec/changes/c/.openspec.yaml"
    assert finding.message =~ "`hlod`"
    assert finding.message =~ "c:"
    assert finding.message =~ "`hold`"
    refute finding.advisory
  end

  @tag scenario: "verification/FR-1271/S2"
  test "verification/FR-1271/S2 each bad hold value is one finding" do
    findings =
      metadata_findings([
        change("empty", "status: approved\nhold: \"\"\n"),
        change("lane", "status: approved\nhold: x\nhold_by: lane\n"),
        change("bare", "status: approved\nhold_by: person\n")
      ])

    assert findings |> Enum.map(& &1.file) |> Enum.sort() ==
             Enum.sort(for id <- ~w(empty lane bare), do: "openspec/changes/#{id}/.openspec.yaml")

    assert metadata_findings([
             change("good", "status: approved\nhold: owner review\nhold_by: orchestrator\n")
           ]) == []
  end

  @tag scenario: "verification/FR-1271/S4"
  test "verification/FR-1271/S4 hold_by owner reads as person" do
    held = change("held", "status: approved\nhold: deferred by the owner\nhold_by: owner\n")

    assert held.metadata["hold_by"] == "person"
    assert metadata_findings([held]) == []
  end

  @tag scenario: "verification/FR-1271/S2"
  test "verification/FR-1271/S2 a hold or skip marker without a reason is a finding" do
    findings =
      metadata_findings([
        change("m", "status: approved\n", "- [ ] 1.1 One {hold: }\n- [ ] 1.2 Two {skip: y}\n")
      ])

    assert [finding] = findings
    assert finding.file == "openspec/changes/m/tasks.md"
    assert finding.message =~ "{hold: }"
  end

  @tag scenario: "verification/FR-1271/S3"
  test "verification/FR-1271/S3 a product's own key passes" do
    yaml = "status: approved\nowner_team: billing\n"

    assert metadata_findings([change("c", yaml)], metadata_keys: ["owner_team"]) == []
    assert [_] = metadata_findings([change("c", yaml)])
  end
end
