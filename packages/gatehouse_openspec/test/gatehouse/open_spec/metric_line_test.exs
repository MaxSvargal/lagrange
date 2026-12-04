defmodule Gatehouse.OpenSpec.MetricLineTest do
  # protects: verification/FR-1380, a new draft declares the metric it moves
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture, except: [messages: 1]

  alias Gatehouse.OpenSpec.{Approve, MetricLine}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @proposal """
  ## Why

  A person names the work to start, and the reason is long enough to read.

  ## What Changes

  - One thing changes.
  """

  @spec_delta """
  ## ADDED Requirements

  ### Requirement: `verification/FR-1380` a thing

  The system SHALL do a thing.

  #### Scenario: it does {#verification/FR-1380/S1}
  - **WHEN** asked
  - **THEN** it does
  """

  defp draft(root, id, created, metric, status \\ "draft") do
    change(root, id, %{"proposal.md" => @proposal, "specs/verification/spec.md" => @spec_delta})
    line = if metric, do: "metric: #{metric}\n", else: ""
    yaml = "status: #{status}\ncreated: #{created}\n" <> line
    put(root, "openspec/changes/#{id}/.openspec.yaml", yaml)
  end

  defp messages(root), do: Enum.map(MetricLine.findings(root), & &1.message)

  defp named(messages, id), do: Enum.filter(messages, &String.starts_with?(&1, id <> ":"))

  @tag scenario: "verification/FR-1380/S1"
  test "a new draft without a metric fails the check", %{tmp_dir: root} do
    config(root, metric_from: "2026-11-21")
    draft(root, "add-a-thing", "2026-11-21", nil)

    assert [message] = messages(root)
    assert message =~ "add-a-thing:"
    assert message =~ "metric:"
    assert {:failed, _} = Gatehouse.Gates.run_check(MetricLine, root)
  end

  @tag scenario: "verification/FR-1380/S2"
  test "a malformed name or direction fails, a well-formed line passes", %{tmp_dir: root} do
    config(root, metric_from: "2026-11-21")
    draft(root, "spaced-name", "2026-11-22", "Turn Time lower")
    draft(root, "unknown-direction", "2026-11-22", "turn_time faster")
    draft(root, "well-formed", "2026-11-22", "turn_time lower")
    messages = messages(root)
    assert [_] = named(messages, "spaced-name")
    assert [_] = named(messages, "unknown-direction")
    assert [] = named(messages, "well-formed")
  end

  @tag scenario: "verification/FR-1380/S3"
  test "an older draft, an approved change and a tree without metric_from are not judged",
       %{tmp_dir: root} do
    config(root, metric_from: "2026-11-21")
    draft(root, "older-draft", "2026-11-20", nil)
    draft(root, "approved-change", "2026-11-22", nil, "approved")

    assert messages(root) == []
    assert {:ok, _} = Gatehouse.Gates.run_check(MetricLine, root)

    config(root, [])
    draft(root, "new-draft", "2026-11-22", nil)
    assert messages(root) == []
  end

  @tag scenario: "verification/FR-1380/S1"
  test "a malformed metric_from is one finding naming the setting", %{tmp_dir: root} do
    config(root, metric_from: "21 November")
    draft(root, "add-a-thing", "2026-11-22", nil)

    assert [message] = messages(root)
    assert message =~ "metric_from"
  end

  @tag scenario: "verification/FR-1380/S4"
  test "approve refuses a draft without its metric", %{tmp_dir: root} do
    config(root, metric_from: "2026-11-21")
    draft(root, "a", "2026-11-21", nil)
    git_init(root)
    commit(root, "fixture")
    yaml = File.read!(Path.join(root, "openspec/changes/a/.openspec.yaml"))

    assert {:ok, %{approved: [], refused: [{"a", reason}], fixes: ["approve.no_metric"]}} =
             Approve.approve(root, ["a"], actor: :person)

    assert reason =~ "metric:"
    assert File.read!(Path.join(root, "openspec/changes/a/.openspec.yaml")) == yaml
    files = root |> Path.join("openspec/changes/a") |> File.ls!() |> Enum.sort()
    assert files == ~w(.openspec.yaml proposal.md specs)
  end
end
