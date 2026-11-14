defmodule Gatehouse.OpenSpec.EvidenceTest do
  # protects: verification/FR-1071
  use ExUnit.Case, async: false
  # Sync: node_cwd -- the task finds its root from the working directory.

  import ExUnit.CaptureIO
  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.Evidence

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @measured "MEASURED 2026-09-07: p95 was 840 ms\nbefore the cache."
  @later "REPORTED 2026-09-09: an operator saw it again."
  @rule "The cache SHALL serve a read within 50 ms."
  @scenario "#### Scenario: once\n\n- WHEN x\n- THEN y"
  @pointer "Evidence: [2026-09-07-cache-reads](../../changes/archive/2026-09-07-cache-reads/specs/reads/spec.md)."

  setup %{tmp_dir: root} do
    cwd = File.cwd!()
    File.cd!(root)
    on_exit(fn -> File.cd!(cwd) end)
    config(root, [])

    :ok
  end

  defp spec(root, body), do: put(root, "openspec/specs/reads/spec.md", body)
  defp read_spec(root), do: File.read!(Path.join(root, "openspec/specs/reads/spec.md"))

  defp archived(root, change, body),
    do: put(root, "openspec/changes/archive/#{change}/specs/reads/spec.md", body)

  defp requirement(paras),
    do:
      Enum.join(["# reads", "## Requirements", "### Requirement: Reads" | paras], "\n\n") <> "\n"

  defp task(argv),
    do:
      capture_io(fn ->
        send(self(), {:result, Mix.Tasks.Gatehouse.Openspec.Evidence.run(argv)})
      end)

  @tag scenario: "verification/FR-1071/S1"
  test "an incident paragraph an archived change holds becomes a pointer, the normative text unchanged",
       %{tmp_dir: root} do
    archived(
      root,
      "2026-09-07-cache-reads",
      "## ADDED\n\n" <> String.replace(@measured, "\n", " ")
    )

    archived(root, "2026-09-12-later", @measured)
    spec(root, requirement([@rule, @measured, @scenario]))

    task([])

    assert read_spec(root) == requirement([@rule, @pointer, @scenario])
    assert Evidence.findings(root) == []
  end

  @tag scenario: "verification/FR-1071/S2"
  test "a dated paragraph no archived delta holds is left and named", %{tmp_dir: root} do
    unanchored = "OBSERVED 2026-09-08: nowhere in the archive."
    normative = "MEASURED 2026-09-07: so the cache SHALL warm first."
    archived(root, "2026-09-07-cache-reads", normative)
    original = requirement([@rule, normative, unanchored, "⚠️ **Not the cache's fault.**"])
    spec(root, original)

    output = task([])

    assert read_spec(root) == original
    assert output =~ "openspec/specs/reads/spec.md:11"
    assert [%{line: 11, message: message}] = Evidence.findings(root)
    assert message =~ "no archived delta holds"
  end

  @tag scenario: "verification/FR-1071/S3"
  test "--check fails naming a movable paragraph and an Evidence line with no link, and writes nothing",
       %{tmp_dir: root} do
    archived(root, "2026-09-07-cache-reads", @measured)
    original = requirement([@rule, @measured, "### Requirement: Writes", @rule, "Evidence: ."])
    spec(root, original)

    error = assert_raise Mix.Error, fn -> task(["--check"]) end

    assert error.message =~ "openspec/specs/reads/spec.md:9"
    assert error.message =~ "openspec/specs/reads/spec.md:16"
    assert read_spec(root) == original
  end

  test "an Evidence line linking a delta that is not there is named", %{tmp_dir: root} do
    File.mkdir_p!(Path.join(root, "openspec/changes"))
    spec(root, requirement([@rule, @pointer]))

    assert [%{line: 9, message: message}] = Evidence.findings(root)
    assert message =~ "does not resolve"

    archived(root, "2026-09-07-cache-reads", "x")
    assert Evidence.findings(root) == []

    spec(root, requirement([@rule, "Evidence: [old](https://example.com/old/spec.md)."]))
    assert Evidence.findings(root) == []
  end

  test "a warning or a paragraph naming an archived change moves; a name archived nowhere stays",
       %{tmp_dir: root} do
    warning = "⚠️ This used to read: the cache served stale rows."
    named = "Introduced by `cache-reads`; see `not-a-change` for the rest."
    plain = "Named by `cache-reads`, but archived nowhere."
    archived(root, "2026-09-07-cache-reads", warning <> "\n\n" <> named)
    spec(root, requirement([@rule, warning, named, plain]))

    Evidence.write(root)

    assert read_spec(root) == requirement([@rule, @pointer, plain])
  end

  test "several moved paragraphs of one requirement share one pointer, and a second run changes nothing",
       %{tmp_dir: root} do
    archived(root, "2026-09-07-cache-reads", @measured)
    archived(root, "2026-09-09-again", @later)
    spec(root, requirement([@measured, @rule, @later]))

    Evidence.write(root)
    once = read_spec(root)

    assert once ==
             requirement([
               "Evidence: [2026-09-07-cache-reads](../../changes/archive/2026-09-07-cache-reads/specs/reads/spec.md), " <>
                 "[2026-09-09-again](../../changes/archive/2026-09-09-again/specs/reads/spec.md).",
               @rule
             ])

    assert Evidence.write(root) == []
    assert read_spec(root) == once
  end

  test "scenarios, fences and derived regions are never touched", %{tmp_dir: root} do
    archived(root, "2026-09-07-cache-reads", @measured)

    original =
      Enum.join(
        ["# reads", "<!-- ash-derived:start -->", @measured, "<!-- ash-derived:end -->"] ++
          [
            "### Requirement: Reads",
            "```text",
            @measured,
            "```",
            "#### Scenario: once",
            @measured
          ],
        "\n\n"
      ) <> "\n"

    spec(root, original)

    assert Evidence.write(root) == []
    assert read_spec(root) == original
  end
end
