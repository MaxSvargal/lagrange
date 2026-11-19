defmodule Gatehouse.OpenSpec.GraphCheckTest do
  # protects: one graph check reports a draft's overlaps, stale deltas, dangling ids, dependencies and guards, and exits 1 only on a blocking one (verification/FR-1343)
  use ExUnit.Case, async: false
  # Sync: node_cwd -- the task finds its root from the working directory.

  import ExUnit.CaptureIO
  import Gatehouse.OpenSpec.TreeFixture
  import Gatehouse.OpenSpec.HistoryFixture, only: [commit!: 3, git!: 2]

  alias Gatehouse.OpenSpec.GraphCheck

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @title "`fixture-loop/FR-155` - a task ends in a named outcome"

  defp living(body),
    do: """
    # fixture-loop

    ## Requirements

    ### Requirement: #{@title}

    #{body}

    #### Scenario: it ends {#fixture-loop/FR-155/S1}
    - **WHEN** a task ends
    - **THEN** it is named
    """

  defp modified(title, body),
    do: """
    ## MODIFIED Requirements

    ### Requirement: #{title}

    #{body}

    #### Scenario: it ends {#fixture-loop/FR-155/S1}
    - **WHEN** a task ends
    - **THEN** it is named
    """

  @added """
  ## ADDED Requirements

  ### Requirement: `fixture-loop/FR-900` - a named outcome is shown

  The runner SHALL show the outcome of `fixture-loop/FR-155`.

  #### Scenario: it shows {#fixture-loop/FR-900/S1}
  - **WHEN** a task ends
  - **THEN** its outcome is shown
  """

  setup %{tmp_dir: root} do
    cwd = File.cwd!()
    File.cd!(root)
    on_exit(fn -> File.cd!(cwd) end)

    git_init(root)
    config(root, [])
    put(root, "openspec/specs/fixture-loop/spec.md", living("The task SHALL end in an outcome."))
    commit!(root, "Start", "2026-11-01T10:00:00Z")

    put(root, "openspec/changes/d/.openspec.yaml", "status: draft\n")

    put(
      root,
      "openspec/changes/d/specs/fixture-loop/spec.md",
      modified(@title, "D's edit SHALL hold.")
    )

    put(root, "openspec/changes/e/.openspec.yaml", "status: approved\n")

    put(
      root,
      "openspec/changes/e/specs/fixture-loop/spec.md",
      modified(@title, "E's edit SHALL hold.")
    )

    commit!(root, "Draft d and e", "2026-11-02T10:00:00Z")

    put(
      root,
      "openspec/specs/fixture-loop/spec.md",
      living("The task SHALL end in a named outcome.")
    )

    landing = commit!(root, "Land a change to FR-155", "2026-11-03T10:00:00Z")

    %{root: root, landing: landing}
  end

  defp task(argv) do
    out =
      capture_io(fn ->
        status =
          try do
            Mix.Task.rerun("gatehouse.openspec.graph_check", argv)
            0
          catch
            :exit, {:shutdown, code} -> code
          end

        send(self(), {:status, status})
      end)

    status = receive do: ({:status, code} -> code)

    {out, status}
  end

  @tag scenario: "verification/FR-1343/S1"
  test "verification/FR-1343/S1 an unordered overlap and a stale delta block", %{
    root: root,
    landing: landing
  } do
    {:ok, report} = GraphCheck.run(root, "d")

    assert [overlap] = Enum.filter(report.findings, &(&1.kind == "overlap"))
    assert overlap.blocking
    assert overlap.ids == ["fixture-loop/FR-155"]
    assert overlap.changes == ["d", "e"]

    assert [stale] = Enum.filter(report.findings, &(&1.kind == "stale_delta"))
    assert stale.blocking
    assert stale.ids == ["fixture-loop/FR-155"]
    assert stale.commit == landing

    {out, status} = task(["d"])
    assert status == 1
    assert out =~ "overlap"
    assert out =~ "stale_delta"
    assert out =~ String.slice(landing, 0, 12)
  end

  test "an intended edit written after the landing is not stale, and an order clears the overlap",
       %{root: root} do
    put(root, "openspec/changes/e/.openspec.yaml", "status: approved\ndepends_on: [d]\n")
    put(root, "openspec/changes/d/proposal.md", "## Why\n\nD edits `fixture-loop/FR-155`.\n")
    put(root, "openspec/changes/e/proposal.md", "## Why\n\nAfter d.\n")
    commit!(root, "Order e after d", "2026-11-04T10:00:00Z")
    put(root, "openspec/changes/d/specs/fixture-loop/spec.md", modified(@title, "D's new edit."))
    commit!(root, "Rebase d's delta", "2026-11-05T10:00:00Z")

    assert {:ok, %{findings: []}} = GraphCheck.run(root, "d")
  end

  test "a MODIFIED title the living spec holds otherwise is a stale delta", %{root: root} do
    retitled = String.replace(@title, " - ", " — ")
    put(root, "openspec/changes/d/specs/fixture-loop/spec.md", modified(retitled, "D's edit."))
    put(root, "openspec/changes/e/.openspec.yaml", "status: approved\ndepends_on: [d]\n")
    commit!(root, "Retitle d", "2026-11-04T10:00:00Z")

    {:ok, report} = GraphCheck.run(root, "d")
    assert [stale] = report.findings
    assert stale.kind == "stale_delta"
    assert stale.message =~ "title"
  end

  test "a dangling id, an unordered provider and a guard are findings", %{root: root} do
    put(root, "openspec/guards.txt", "fixture-loop/FR-155\n")

    put(root, "openspec/changes/a/.openspec.yaml", "status: draft\n")

    put(
      root,
      "openspec/changes/a/specs/fixture-loop/spec.md",
      String.replace(@added, "900", "901")
    )

    put(root, "openspec/changes/g/.openspec.yaml", "status: draft\ndepends_on: [nowhere]\n")
    put(root, "openspec/changes/g/proposal.md", "## Why\n\nIt cites `ghost-loop/FR-#{777}`.\n")

    put(
      root,
      "openspec/changes/g/specs/fixture-loop/spec.md",
      modified("`fixture-loop/FR-901` - a named outcome is shown", "G's edit.") <>
        "\n## REMOVED Requirements\n\n### Requirement: #{@title}\n\n**Reason**: gone\n"
    )

    commit!(root, "Draft g", "2026-11-04T10:00:00Z")

    {:ok, report} = GraphCheck.run(root, "g")
    kinds = report.findings |> Enum.map(&{&1.kind, &1.ids}) |> Enum.sort()

    assert {"dangling", ["ghost-loop/FR-#{777}"]} in kinds
    assert {"dependency", ["fixture-loop/FR-901"]} in kinds
    assert {"guard", ["fixture-loop/FR-155"]} in kinds
    assert Enum.any?(report.findings, &(&1.kind == "dependency" and &1.message =~ "nowhere"))
  end

  @tag scenario: "verification/FR-1343/S2"
  test "verification/FR-1343/S2 a clean draft", %{root: root} do
    put(root, "openspec/changes/f/.openspec.yaml", "status: draft\ndepends_on: [e]\n")
    put(root, "openspec/changes/f/proposal.md", "## Why\n\nIt shows `fixture-loop/FR-155`.\n")
    put(root, "openspec/changes/f/specs/fixture-loop/spec.md", @added)
    commit!(root, "Draft f", "2026-11-04T10:00:00Z")
    git!(root, ~w(status --short))

    {out, status} = task(["f", "--json"])
    assert status == 0
    assert %{"change" => "f", "findings" => [], "base" => base} = JSON.decode!(out)
    assert base == git!(root, ~w(rev-parse HEAD))
  end
end
