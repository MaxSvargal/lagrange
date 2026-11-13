defmodule Gatehouse.OpenSpec.LessonsTest do
  # protects: verification/FR-1016
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.Lessons

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @delta """
  ## ADDED Requirements

  ### Requirement: `fixture-lessons/FR-1` — a thing

  The thing SHALL hold.

  #### Scenario: it holds {#fixture-lessons/FR-1/S1}
  - **GIVEN** a thing
  - **WHEN** it runs
  - **THEN** it holds
  """

  setup %{tmp_dir: root} do
    put(
      root,
      "openspec/lessons.tsv",
      row("credo: x", "-", "open") <> row("deploy: y", "-", "open")
    )

    :ok
  end

  defp guarded(root, id, lessons) do
    entries =
      Enum.map_join(lessons, fn {sig, req, check} ->
        "  - signature: \"#{sig}\"\n    requirement: #{req}\n    check: #{check}\n"
      end)

    change(root, id, %{
      "specs/fixture-lessons/spec.md" => @delta,
      "contract.yaml" =>
        "scenarios:\n  - id: fixture-lessons/FR-1/S1\n    test: test/thing_test.exs\nlessons:\n" <>
          entries
    })
  end

  defp failed(root), do: Enum.map(Lessons.findings(root, steps: ["credo"]), & &1.message)

  defp row(sig, req, status),
    do: Enum.join(["2026-11-01T00:00:00Z", sig, "gate", 1, req, status], "\t") <> "\n"

  @tag scenario: "verification/FR-1016/S1"
  test "a gate step, a contract test and a mix task guard a ledger signature",
       %{tmp_dir: root} do
    put(root, "lib/mix/tasks/thing.check.ex", "")
    git_init(root)
    commit(root, "a")

    guarded(root, "guard-a-thing", [
      {"credo: x", "fixture-lessons/FR-1", "credo"},
      {"credo: x", "fixture-lessons/FR-1", "test/thing_test.exs"},
      {"deploy: y", "fixture-lessons/FR-1", "mix thing.check"}
    ])

    assert failed(root) == []
  end

  @tag scenario: "verification/FR-1016/S2"
  test "a prose guard fails naming the change and the entry", %{tmp_dir: root} do
    guarded(root, "guard-in-prose", [{"credo: x", "fixture-lessons/FR-1", "AGENTS.md"}])

    assert [message] = failed(root)
    assert message =~ "guard-in-prose lessons entry 1"
    assert message =~ "`AGENTS.md` is a Markdown file"
  end

  @tag scenario: "verification/FR-1016/S3"
  test "a requirement outside the change's delta and an unknown signature fail",
       %{tmp_dir: root} do
    guarded(root, "guard-elsewhere", [{"lint: z", "fixture-lessons/FR-2", "credo"}])

    assert [unknown, outside] = failed(root)
    assert unknown =~ "`lint: z` has no row"
    assert outside =~ "`fixture-lessons/FR-2` is not in the change's spec delta"
  end

  test "a guarded ledger row whose requirement no spec holds fails", %{tmp_dir: root} do
    put(root, "openspec/lessons.tsv", row("credo: x", "fixture-lessons/FR-9", "guarded"))
    put(root, "openspec/specs/fixture-lessons/spec.md", @delta)

    assert [message] = failed(root)
    assert message =~ "`fixture-lessons/FR-9`, which no spec or open change holds"
  end

  @tag scenario: "verification/FR-1016/S4"
  test "entries are the signature and requirement of each lesson", %{tmp_dir: root} do
    guarded(root, "guard-two", [
      {"credo: x", "fixture-lessons/FR-1", "credo"},
      {"deploy: y", "fixture-lessons/FR-1", "credo"}
    ])

    assert Lessons.entries(root, "openspec/changes/guard-two") == [
             {"credo: x", "fixture-lessons/FR-1"},
             {"deploy: y", "fixture-lessons/FR-1"}
           ]

    Gatehouse.Lessons.guard(root, Lessons.entries(root, "openspec/changes/guard-two"))

    assert [_, _, a, b] = Gatehouse.Lessons.read(Gatehouse.Lessons.ledger(root))
    assert {a.status, a.requirement, b.status} == {"guarded", "fixture-lessons/FR-1", "guarded"}
  end
end
