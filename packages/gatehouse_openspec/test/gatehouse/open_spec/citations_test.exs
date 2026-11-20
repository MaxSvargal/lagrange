defmodule Gatehouse.OpenSpec.CitationsTest do
  # protects: verification/FR-1018
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.Citations

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: root} do
    put(
      root,
      "packages/gatehouse/lib/gatehouse/catches.ex",
      Enum.map_join(1..40, &"line #{&1}\n")
    )

    put(root, "mix.exs", "a\nb\nc\n")
    put(root, "packages/gatehouse/mix.exs", "a\nb\nc\n")
    git_init(root)
    commit(root, "a")
    :ok
  end

  defp proposal(root, id, why, created \\ "2026-11-20", design \\ "") do
    change(root, id, %{
      "proposal.md" => "## Why\n\n#{why}\n\n## What Changes\n\n- x\n",
      "design.md" => design
    })

    put(root, "openspec/changes/#{id}/.openspec.yaml", "status: draft\ncreated: #{created}\n")
  end

  defp failed(root), do: Enum.map(Citations.findings(root, since: ~D[2026-11-12]), & &1.message)

  @tag scenario: "verification/FR-1018/S1"
  test "a line past the file's end fails naming the citation and the length", %{tmp_dir: root} do
    proposal(root, "cite-past-end", "Lost rows at `catches.ex:900`.")
    proposal(root, "cite-inside", "Lost rows at `catches.ex:12` to `:40`.")
    proposal(root, "cite-old", "Lost rows at `catches.ex:900`.", "2026-11-01")

    assert failed(root) == [
             "cite-past-end: `catches.ex:900`: packages/gatehouse/lib/gatehouse/catches.ex has 40 lines"
           ]
  end

  @tag scenario: "verification/FR-1018/S2"
  test "an ambiguous basename asks for a longer path", %{tmp_dir: root} do
    proposal(root, "cite-ambiguous", "Versions at `mix.exs:3`.")
    proposal(root, "cite-written", "Versions at `packages/gatehouse/mix.exs:3`.")
    proposal(root, "cite-missing", "Versions at `nowhere.ex:3`.")

    assert [ambiguous, missing] = failed(root)
    assert missing =~ "cite-missing: `nowhere.ex:3`: no file"

    assert ambiguous =~
             "cite-ambiguous: `mix.exs:3`: 2 files end in `mix.exs`; give a longer path"
  end

  @tag scenario: "verification/FR-1018/S2"
  test "an ambiguous root file names its root form, which resolves", %{tmp_dir: root} do
    proposal(root, "cite-root-ambiguous", "Versions at `mix.exs:3`.")
    proposal(root, "cite-root-written", "Versions at `./mix.exs:3`.")
    proposal(root, "cite-nested-suffix", "Rows at `gatehouse/mix.exs:3`.")

    assert failed(root) == [
             "cite-root-ambiguous: `mix.exs:3`: 2 files end in `mix.exs`; give a longer path " <>
               "(`./mix.exs` for the root one)"
           ]
  end

  @tag scenario: "verification/FR-1018/S3"
  test "a citation to another repository is not resolved", %{tmp_dir: root} do
    proposal(root, "cite-remote", "The deploy at `shop@13b01a9ef:ops/host/deploy.sh:179`.")

    assert failed(root) == []
  end

  @tag scenario: "verification/FR-1018/S4"
  test "a Why citing nothing fails naming the change", %{tmp_dir: root} do
    proposal(root, "cite-nothing", "It felt slow.")

    proposal(
      root,
      "cite-evidence",
      "See Evidence.",
      "2026-11-20",
      "## Evidence\n\n```\n$ mix x\n```\n"
    )

    proposal(root, "cite-evidence-missing", "See Evidence.")

    assert failed(root) == [
             "cite-evidence-missing: the Why cites no file, repository or `## Evidence`",
             "cite-nothing: the Why cites no file, repository or `## Evidence`"
           ]
  end

  @tag scenario: "verification/FR-1018/S5"
  test "an extensionless path is resolved", %{tmp_dir: root} do
    put(root, "ops/bin/run-gate", Enum.map_join(1..20, &"line #{&1}\n"))
    git_init(root)
    commit(root, "b")
    proposal(root, "cite-script", "Run at `ops/bin/run-gate:30` and `ops/bin/run-gate:12`.")
    proposal(root, "cite-word", "Looked at `S1:2` only.")

    assert failed(root) == [
             "cite-script: `ops/bin/run-gate:30`: ops/bin/run-gate has 20 lines",
             "cite-word: the Why cites no file, repository or `## Evidence`"
           ]
  end

  test "without the origin change archived no change is covered", %{tmp_dir: root} do
    proposal(root, "cite-nothing", "It felt slow.")

    assert Citations.findings(root) == []

    put(root, "openspec/changes/archive/2026-11-15-learn-from-each-incident/specs/v/spec.md", "x")

    assert [_] = Citations.findings(root)
  end
end
