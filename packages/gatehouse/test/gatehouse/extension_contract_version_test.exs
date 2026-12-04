defmodule Gatehouse.ExtensionContractVersionTest do
  use ExUnit.Case, async: true

  alias Gatehouse.ExtensionPoints

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @whole [
    id: "platform/FR-0001",
    contributors: [:product],
    merge: :append,
    tier: :extension,
    contract_test: Kernel,
    since: "1.0"
  ]

  defp point(name, declaration \\ @whole) do
    %{
      module: Fr269.Contract,
      kind: :callback,
      name: name,
      arity: 0,
      package: "fr269",
      module_tier: :extension,
      declaration: declaration
    }
  end

  defp base(version, names),
    do: %{version: version, labels: MapSet.new(names, &"Fr269.Contract.#{&1}/0")}

  @tag scenario: "platform/FR-269/S1"
  test "an added point raises the minor version" do
    points = [point(:queues), point(:packages)]
    base = base("1.0", [:queues])

    assert [finding] = ExtensionPoints.version_findings(points, "1.0", base, "")
    assert finding.message =~ "Fr269.Contract.packages/0"
    assert finding.message =~ "write 1.1"

    assert ExtensionPoints.version_findings(points, "1.1", base, "") == []
  end

  test "a point's since past the contract version is a finding" do
    points = [point(:packages, Keyword.put(@whole, :since, "1.2"))]

    assert [finding] = ExtensionPoints.version_findings(points, "1.1", :none, "")
    assert finding.message =~ "`since` 1.2"
  end

  test "a base with no contract version compares nothing" do
    assert ExtensionPoints.version_findings([point(:packages)], "1.0", base(nil, []), "") == []
  end

  test "the base's points are read from its sources", %{tmp_dir: dir} do
    path = Path.join(dir, "packages/fr269/lib/contract.ex")
    File.mkdir_p!(Path.dirname(path))

    File.write!(path, """
    defmodule Fr269.Contract do
      @point [tier: :extension]

      @doc "The queues."
      @doc extension_point: [id: "platform/FR-0001"] ++ @point
      @callback queues() :: [atom()]

      @callback plain() :: :ok

      @doc extension_point: [id: "platform/FR-0001"]
      @spec read(keyword(), keyword()) :: list()
      def read(settings, opts \\\\ []), do: settings ++ opts
    end
    """)

    assert ExtensionPoints.source_labels(dir) ==
             MapSet.new(["Fr269.Contract.queues/0", "Fr269.Contract.read/2"])
  end

  defp deprecated(dir, deprecated) do
    path = Path.join(dir, "openspec/changes/drop-packages/tasks.md")
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, "## 2. Removal\n\n- [ ] 2.1 Remove the old point\n- [x] 2.2 Done\n")
    path = Path.join(dir, "openspec/changes/other-change/tasks.md")
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, "- [ ] 3.1 Something else\n")

    ExtensionPoints.declaration_findings(
      [point(:old_packages, @whole ++ [deprecated: deprecated])],
      MapSet.new(["platform/FR-0001"]),
      MapSet.new(),
      ExtensionPoints.open_tasks(dir)
    )
  end

  @tag scenario: "platform/FR-269/S3"
  test "a shim with no removal task is refused", %{tmp_dir: dir} do
    shim = [replacement: "Fr269.Contract.packages/0", removal: "2027-01-31"]

    assert [finding] = deprecated(dir, shim)
    assert finding.message =~ "Fr269.Contract.old_packages/0"
    assert finding.message =~ "removal_task"

    for task <- ["drop-packages 2.2", "other-change 2.1", "drop-packages 9.9"] do
      assert [finding] = deprecated(dir, shim ++ [removal_task: task])
      assert finding.message =~ "Fr269.Contract.old_packages/0"
      assert finding.message =~ task
    end

    assert deprecated(dir, shim ++ [removal_task: "drop-packages 2.1"]) == []
  end

  test "a shim with no removal date is refused", %{tmp_dir: dir} do
    assert [finding] =
             deprecated(dir, replacement: "x", removal_task: "drop-packages 2.1")

    assert finding.message =~ "`removal`"
  end

  @breaking """
  # Changelog

  ## Unreleased

  ### Breaking

  - `Fr269.Contract.packages/0` is gone: contribute to `host_packages`.
  """

  @tag scenario: "platform/FR-269/S4"
  test "a break names the products it affects" do
    points = [point(:queues)]
    base = base("1.3", [:queues, :packages])

    assert [finding] = ExtensionPoints.version_findings(points, "2.0", base, @breaking)
    assert finding.message =~ "Fr269.Contract.packages/0"
    assert finding.message =~ "Affects:"

    affects = String.trim_trailing(@breaking) <> "\n  Affects: none known\n"
    assert ExtensionPoints.version_findings(points, "2.0", base, affects) == []
  end

  test "a removed point without a major raise is refused" do
    points = [point(:queues)]
    base = base("1.3", [:queues, :packages])

    assert [finding] = ExtensionPoints.version_findings(points, "1.4", base, @breaking)
    assert finding.message =~ "Fr269.Contract.packages/0"
    assert finding.message =~ "write 2.0"
  end
end
