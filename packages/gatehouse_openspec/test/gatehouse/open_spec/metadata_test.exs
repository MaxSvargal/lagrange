defmodule Gatehouse.OpenSpec.MetadataTest do
  use ExUnit.Case, async: true

  alias Gatehouse.OpenSpec.{Metadata, Status, Tree, TreeFixture}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  describe "one key written in place" do
    @tag scenario: "verification/FR-1024/S1"
    test "sets the key and leaves the comment and the other keys byte for byte" do
      before = """
      # owned by the sales stream
      schema: resher
      status: draft
      depends_on: ["12"]
      """

      assert Metadata.put(before, "status", "approved") == """
             # owned by the sales stream
             schema: resher
             status: approved
             depends_on: ["12"]
             """
    end

    @tag scenario: "verification/FR-1024/S1"
    test "replaces a block value's lines and appends an absent key", %{tmp_dir: root} do
      path = Path.join(root, ".openspec.yaml")
      File.write!(path, "depends_on:\n  - a\n  - b\n# kept\nstatus: draft\n")

      Metadata.put!(path, "depends_on", ["c"])
      Metadata.put!(path, "plan", "ready")

      assert File.read!(path) == "depends_on: [c]\n# kept\nstatus: draft\nplan: ready\n"
      assert {:ok, %{"depends_on" => ["c"], "plan" => "ready"}} = Metadata.parse(File.read!(path))
    end

    @tag scenario: "verification/FR-1024/S1"
    test "a value that would read back as another type is quoted" do
      text = Metadata.put("", "depends_on", ["12", "add-x", "true"])

      assert {:ok, %{"depends_on" => ["12", "add-x", "true"]}} = Metadata.parse(text)
    end

    @tag scenario: "verification/FR-1024/S1"
    test "the status fix writes through it", %{tmp_dir: root} do
      TreeFixture.put(
        root,
        "openspec/changes/old/.openspec.yaml",
        "# a note\nstatus: proposed\ndepends_on: [\"12\"]\n"
      )

      settings = Gatehouse.OpenSpec.validate([])
      tree = Tree.load(root, settings)

      assert Status.fix(root, Status.offenders(tree, settings), settings) == []

      assert File.read!(Path.join(root, "openspec/changes/old/.openspec.yaml")) ==
               "# a note\nstatus: draft\ndepends_on: [\"12\"]\n"
    end
  end

  describe "a list read" do
    @tag scenario: "verification/FR-1024/S2"
    test "a block list over two lines reads as both names" do
      {:ok, metadata} = Metadata.parse("status: draft\ndepends_on:\n  - add-orders\n  - 12\n")

      assert Metadata.names(metadata, "depends_on") == ["add-orders", "12"]
    end

    @tag scenario: "verification/FR-1024/S2"
    test "the tree carries the parsed keys, and a file that does not parse is a status finding",
         %{tmp_dir: root} do
      TreeFixture.put(
        root,
        "openspec/changes/a/.openspec.yaml",
        "status: draft\ndepends_on:\n  - b\n  - c\n"
      )

      TreeFixture.put(root, "openspec/changes/b/.openspec.yaml", "status: [draft\n")
      settings = Gatehouse.OpenSpec.validate([])
      tree = Tree.load(root, settings)

      assert [%{metadata: %{"depends_on" => ["b", "c"]}}, %{metadata: %{}}] = tree.changes

      assert [%{file: "openspec/changes/b/.openspec.yaml", message: message}] =
               Enum.filter(Status.tree_findings(tree, settings), &(&1.rule == "change status"))

      assert message =~ "does not parse as YAML"
    end
  end

  describe "gate incidents" do
    @tag subject: "Gatehouse.OpenSpec.Metadata.gate_incidents/2#entries"
    test "each entry reads as its step and log" do
      {:ok, metadata} =
        Metadata.parse(
          "gate_incident:\n  - step: dialyzer_beside\n    log: evidence/prepush.log\n"
        )

      assert Metadata.gate_incidents(metadata, "add-c") ==
               {:ok, [%{step: "dialyzer_beside", log: "evidence/prepush.log"}]}

      assert Metadata.gate_incidents(%{}, "add-c") == {:ok, []}
    end

    @tag subject: "Gatehouse.OpenSpec.Metadata.gate_incidents/2#no-log"
    test "an entry with no log is reported with its change and key" do
      {:ok, metadata} = Metadata.parse("gate_incident: [{step: c}]\n")

      assert {:error, reason} = Metadata.gate_incidents(metadata, "add-c")
      assert reason =~ "add-c"
      assert reason =~ "gate_incident:"
      assert reason =~ "missing `log:`"
    end

    @tag subject: "Gatehouse.OpenSpec.Metadata.gate_incidents/2#no-list"
    test "a value that is no list is reported with its change and key" do
      {:ok, metadata} = Metadata.parse("gate_incident: c\n")

      assert {:error, reason} = Metadata.gate_incidents(metadata, "add-c")
      assert reason =~ "add-c: `gate_incident:` holds"
    end
  end
end
