defmodule Gatehouse.OpenSpec.StatusTest do
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.{Status, Tree}

  @settings Gatehouse.OpenSpec.validate([])

  describe "operator markers" do
    defp tree_with(tasks) do
      %Tree{
        changes: [
          %{
            id: "a-change",
            yaml_path: "c/.openspec.yaml",
            yaml: "status: in-progress\n",
            metadata: %{"status" => "in-progress"},
            metadata_error: nil,
            tasks_path: "c/tasks.md",
            tasks: tasks
          }
        ]
      }
    end

    @tag subject: "Gatehouse.OpenSpec.Status/operator-only-change-waits-apart"
    test "a change whose only unticked tasks carry the marker is operator-waiting, not open" do
      tree = tree_with("- [x] 1.1 Done\n- [ ] 1.2 Rotate the key {operator: holds the key}\n")

      assert [
               %{
                 id: "a-change",
                 open: 0,
                 operator: [%{task: "1.2 Rotate the key", what: "holds the key"}]
               }
             ] = Status.waiting(tree)
    end

    @tag subject: "Gatehouse.OpenSpec.Status/mixed-change-counts-its-open-work"
    test "open work and a wrapped operator task are told apart" do
      tree =
        tree_with("- [ ] 1.1 Build it\n- [ ] 1.2 Rotate\n  the key {operator: holds the key}\n")

      assert [%{open: 1, operator: [%{task: "1.2 Rotate the key"}]}] = Status.waiting(tree)
    end

    @tag subject: "Gatehouse.OpenSpec.Status/ticked-operator-task-waits-for-nothing"
    test "a ticked marker waits for nothing, and a change with no unticked task is not listed" do
      assert Status.waiting(tree_with("- [x] 1.1 Rotate {operator: holds the key}\n")) == []
    end

    @tag subject: "Gatehouse.OpenSpec.Status/empty-operator-marker-is-a-finding"
    test "an empty marker is a finding naming the task" do
      tree = tree_with("- [ ] 1.2 Rotate the key {operator: }\n")

      assert [%{rule: "operator marker", file: "c/tasks.md", message: message}] =
               Status.marker_findings(tree)

      assert message =~ "1.2 Rotate the key"
      assert Enum.any?(Status.tree_findings(tree, @settings), &(&1.rule == "operator marker"))
    end
  end

  defp status_of(body) do
    {:ok, metadata} = Gatehouse.OpenSpec.Metadata.parse(body)
    Gatehouse.OpenSpec.Metadata.text(metadata, "status")
  end

  describe "the field is present" do
    test "a body with no status: line states none" do
      assert status_of("id: narrate-the-wait\nblast_radius: small\n") == nil
    end

    test "a missing field is its own verdict, not a default" do
      assert Status.verdict(nil, false, @settings) == :missing
      assert Status.verdict(nil, true, @settings) == :missing
    end

    test "the quotes a YAML author may write around it are not part of it" do
      assert status_of(~s(status: "in-progress"\n)) == "in-progress"
    end

    test "a later line does not hide it, nor a leading one shadow a later field" do
      assert status_of("id: x\nstatus: verified\nautonomy: high\n") == "verified"
    end
  end

  describe "the field is in the vocabulary" do
    for word <- ~w(draft approved in-progress verified archived) do
      test "#{word} is a state" do
        assert Status.verdict(unquote(word), false, @settings) == :ok
      end
    end

    # The two words that predate `docs/agents/triage-labels.md`. They are a
    # rename with a known target rather than a guess, which is why they are a
    # separate verdict from `:unknown` -- `--fix` may rewrite these and must
    # never rewrite one it has to invent a target for.
    test "proposed and complete are off-vocabulary rather than unknown" do
      assert Status.verdict("proposed", false, @settings) == :off_vocabulary
      assert Status.verdict("complete", false, @settings) == :off_vocabulary
    end

    test "a word nobody has a rename for is unknown" do
      assert Status.verdict("wip", false, @settings) == :unknown
    end
  end

  describe "draft does not sit beside a ticked box" do
    test "draft with work ticked is the offence" do
      assert Status.verdict("draft", true, @settings) == :draft_with_work
    end

    test "draft with nothing ticked is fine" do
      assert Status.verdict("draft", false, @settings) == :ok
    end

    # Only `draft` claims no work has started. `approved` and `in-progress`
    # both sit legitimately beside a tick, and charging them would make the
    # gate red for every change in flight.
    test "no other state is charged for a tick" do
      assert Status.verdict("approved", true, @settings) == :ok
      assert Status.verdict("in-progress", true, @settings) == :ok
      assert Status.verdict("verified", true, @settings) == :ok
    end

    # A rename is decided before the tick is looked at: `proposed` beside a
    # tick is still a rename to `draft`, and calling it `:draft_with_work`
    # would have `--fix` write `in-progress` over a word whose meaning nobody
    # has settled.
    test "an off-vocabulary word beside a tick is still a rename" do
      assert Status.verdict("proposed", true, @settings) == :off_vocabulary
    end
  end

  describe "over a tree" do
    @describetag tmp_dir: Gatehouse.Tests.TmpDir.run()

    test "each offender is a finding, and the fix rewrites only the mechanical ones", %{
      tmp_dir: root
    } do
      put(root, "openspec/changes/fine/.openspec.yaml", "status: draft\n")
      put(root, "openspec/changes/old/.openspec.yaml", "status: proposed\n")
      put(root, "openspec/changes/busy/.openspec.yaml", "id: busy\nstatus: draft\n")
      put(root, "openspec/changes/busy/tasks.md", "- [x] 1.1 Done.\n")
      put(root, "openspec/changes/none/.openspec.yaml", "id: none\n")

      assert root |> Status.findings() |> Enum.map(& &1.file) ==
               ~w(openspec/changes/busy/.openspec.yaml openspec/changes/none/.openspec.yaml
                  openspec/changes/old/.openspec.yaml)

      left = Status.fix(root, Status.offenders(Tree.load(root), @settings), @settings)

      assert [%{id: "none", verdict: :missing}] = left

      assert File.read!(Path.join(root, "openspec/changes/busy/.openspec.yaml")) =~
               "status: in-progress"

      assert File.read!(Path.join(root, "openspec/changes/old/.openspec.yaml")) ==
               "status: draft\n"
    end

    test "the vocabulary comes from the openspec: section", %{tmp_dir: root} do
      config(root, statuses: ~w(open closed), renames: %{})
      put(root, "openspec/changes/a/.openspec.yaml", "status: open\n")
      put(root, "openspec/changes/b/.openspec.yaml", "status: draft\n")

      assert [%{file: "openspec/changes/b/.openspec.yaml", message: message}] =
               Status.findings(root)

      assert message =~ "open | closed"
    end
  end

  describe "land metadata" do
    defp land_findings(yaml) do
      {:ok, metadata} = Gatehouse.OpenSpec.Metadata.parse(yaml)

      change = %{
        id: "c",
        yaml_path: "openspec/changes/c/.openspec.yaml",
        yaml: yaml,
        metadata: metadata,
        metadata_error: nil,
        tasks_path: "openspec/changes/c/tasks.md",
        tasks: "- [ ] 1.1 One\n"
      }

      Status.metadata_findings(%Tree{changes: [change]}, @settings)
    end

    @tag scenario: "coding-loop/FR-10311/S1"
    test "land is a known key whose one value is whole" do
      assert land_findings("status: approved\nland: whole\n") == []
      assert [%{message: message}] = land_findings("status: approved\nland: parts\n")
      assert message =~ "`land:` takes the one value `whole`"
    end
  end
end
