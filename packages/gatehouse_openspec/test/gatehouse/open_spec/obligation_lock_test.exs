defmodule Gatehouse.OpenSpec.ObligationLockTest do
  use ExUnit.Case, async: true
  use ExUnitProperties

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.ObligationLock

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @spec_path "openspec/specs/billing/spec.md"
  @lock "openspec/specs/obligations.lock"

  @spec_text """
  # billing

  ## Requirements

  ### Requirement: `billing/FR-001` — a charge is taken once

  A charge SHALL be taken once per period. The reason is the bank's retry
  policy, which repeats a request it timed out on.

  #### Scenario: a retried charge is not taken twice {#billing/FR-001/S1}
  - **WHEN** the bank times out and the charge is retried
  - **THEN** one charge is taken

  #### Scenario: a new period charges again {#billing/FR-001/S2}
  - **WHEN** a period ends
  - **THEN** the next charge is taken

  <!-- ash-derived:start billing -->
  ### `Lagrange.Billing.Charge`
  The table MUST list every attribute.
  <!-- ash-derived:end billing -->
  """

  setup %{tmp_dir: root} do
    config(root, lock: @lock)
    put(root, @spec_path, @spec_text)
    put(root, @lock, "")
    ObligationLock.write(root)
    assert ObligationLock.findings(root) == []
    :ok
  end

  defp edit(root, from, to) do
    text = File.read!(Path.join(root, @spec_path))
    assert text =~ from
    put(root, @spec_path, String.replace(text, from, to))
  end

  @tag scenario: "verification/FR-072/S1"
  test "a reworded obligation fails naming its requirement", %{tmp_dir: root} do
    edit(root, "taken once per period", "taken twice per period")

    assert messages(ObligationLock.findings(root)) == [
             "#{@lock}: obligation lock: billing/FR-001: its normative sentences differ from its row"
           ]
  end

  @tag scenario: "verification/FR-072/S2"
  test "a deleted rationale sentence leaves the lock passing", %{tmp_dir: root} do
    edit(
      root,
      " The reason is the bank's retry\npolicy, which repeats a request it timed out on.",
      ""
    )

    assert ObligationLock.findings(root) == []
  end

  @tag scenario: "verification/FR-072/S3"
  test "a dropped scenario fails naming its requirement", %{tmp_dir: root} do
    edit(
      root,
      "#### Scenario: a new period charges again {#billing/FR-001/S2}\n- **WHEN** a period ends\n- **THEN** the next charge is taken\n",
      ""
    )

    assert messages(ObligationLock.findings(root)) == [
             "#{@lock}: obligation lock: billing/FR-001: its scenarios differ from its rows: billing/FR-001/S2"
           ]
  end

  @tag scenario: "verification/FR-072/S4"
  test "a shortened THEN clause fails naming its requirement", %{tmp_dir: root} do
    edit(root, "- **THEN** one charge is taken", "- **THEN** one charge")

    assert messages(ObligationLock.findings(root)) == [
             "#{@lock}: obligation lock: billing/FR-001: its scenarios differ from its rows: billing/FR-001/S1"
           ]
  end

  test "a derived region and a row naming no requirement", %{tmp_dir: root} do
    edit(root, "MUST list every attribute", "MUST list some attributes")
    assert ObligationLock.findings(root) == []

    File.write!(
      Path.join(root, @lock),
      File.read!(Path.join(root, @lock)) <> "billing/FR-009\tabc\n"
    )

    assert messages(ObligationLock.findings(root)) == [
             "#{@lock}: obligation lock: billing/FR-009: a row names no living requirement"
           ]
  end

  defp word, do: StreamData.string(?a..?z, min_length: 1, max_length: 8)

  defp sentence(normative?) do
    gen all(words <- StreamData.list_of(word(), min_length: 2, max_length: 8)) do
      [first | rest] = words
      verb = if normative?, do: ["SHALL"], else: []
      Enum.join([String.capitalize(first) | verb ++ rest], " ") <> "."
    end
  end

  defp body do
    gen all(
          sentences <-
            StreamData.list_of(
              StreamData.one_of([sentence(true), sentence(false)]),
              min_length: 1,
              max_length: 8
            )
        ) do
      sentences
    end
  end

  defp wrap(sentences, width) do
    sentences
    |> Enum.join(" ")
    |> String.split(" ")
    |> Enum.chunk_every(width)
    |> Enum.map(&Enum.join(&1, " "))
  end

  defp requirement(lines, clause \\ "- **THEN** one charge is taken") do
    ["### Requirement: `billing/FR-001` — p", "" | lines] ++
      ["", "#### Scenario: s {#billing/FR-001/S1}", "- **WHEN** a", clause]
  end

  defp row(lines), do: ObligationLock.spec_rows("billing", Enum.join(lines, "\n"))

  @tag scenario: "verification/FR-072/S5"
  property "non-normative sentences inserted, removed or rewrapped leave the row unchanged" do
    check all(
            sentences <- body(),
            extra <- StreamData.list_of(sentence(false), max_length: 4),
            at <- StreamData.integer(0..length(sentences)),
            width <- StreamData.integer(1..12)
          ) do
      base = row(requirement(wrap(sentences, 80)))
      normative = Enum.filter(sentences, &(&1 =~ "SHALL"))

      assert row(requirement(wrap(List.insert_at(sentences, at, extra) |> List.flatten(), width))) ==
               base

      assert row(requirement(wrap(normative, width))) == base
    end
  end

  property "a one-character edit in a normative sentence or a scenario clause changes the row" do
    check all(
            required <- sentence(true),
            others <- body(),
            at <- StreamData.integer(0..length(others)),
            sentences = List.insert_at(others, at, required),
            normative = Enum.filter(sentences, &(&1 =~ "SHALL")),
            pick <- StreamData.integer(0..(length(normative) - 1))
          ) do
      base = row(requirement(sentences))
      target = Enum.at(normative, pick)
      edited = String.replace(target, "SHALL", "SHALL x", global: false)
      changed = Enum.map(sentences, &if(&1 == target, do: edited, else: &1))

      refute row(requirement(changed)) == base
      refute row(requirement(sentences, "- **THEN** one charge is takem")) == base
    end
  end
end
