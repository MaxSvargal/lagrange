defmodule Ops.Gates.OldNamesTest do
  @moduledoc "`testing/FR-309`: the framework tree names no old product outside its allowlist."
  use ExUnit.Case, async: true

  alias Ops.Gates.SourceRules

  @moduletag :tmp_dir

  setup %{tmp_dir: dir} do
    {_, 0} = System.cmd("git", ["init", "-q"], cd: dir)
    :ok
  end

  defp put(dir, rel, body) do
    path = Path.join(dir, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  @tag scenario: "testing/FR-309/S1"
  test "no row lets the starter say the old name", %{tmp_dir: dir} do
    SourceRules.load()
    put(dir, "packages/pkg/priv/templates/starter/config.eex", "AXONN_DB_HOST\n")
    put(dir, "ops/baselines/old_names.tsv", "packages/**\tAXONN_DB_HOST\twide\n")

    assert [%{file: "packages/pkg/priv/templates/starter/config.eex", line: 1}] =
             SourceRules.findings(dir, "old_names")
  end

  @tag scenario: "testing/FR-309/S1"
  test "a new old name fails the gate", %{tmp_dir: dir} do
    SourceRules.load()
    put(dir, "packages/pkg/lib/pkg.ex", "defmodule Pkg do\n  @knob \"AXONN_NEW_KNOB\"\nend\n")
    put(dir, "packages/pkg/CHANGELOG.md", "- renamed AXONN_OLD_KNOB\n")
    put(dir, "ops/baselines/old_names.tsv", "packages/other/**\taxonn\tunrelated\n")

    assert [%{file: "packages/pkg/lib/pkg.ex", line: 2, message: message}] =
             SourceRules.findings(dir, "old_names")

    assert message =~ "ops/baselines/old_names.tsv"
  end

  @tag scenario: "testing/FR-309/S1"
  test "a test kit's file is scanned though the other source rules leave it out", %{tmp_dir: dir} do
    SourceRules.load()

    put(
      dir,
      "packages/lagrange_test_kit/lib/lagrange_test_kit/kit.ex",
      "@knob \"AXONN_NEW_KNOB\"\n"
    )

    put(dir, "ops/baselines/old_names.tsv", "packages/other/**\taxonn\tunrelated\n")

    assert [%{file: "packages/lagrange_test_kit/lib/lagrange_test_kit/kit.ex", line: 1}] =
             SourceRules.findings(dir, "old_names")
  end

  @tag scenario: "testing/FR-309/S2"
  test "an allowlisted name passes", %{tmp_dir: dir} do
    SourceRules.load()
    put(dir, "packages/pkg/lib/pkg.ex", "System.get_env(\"AXONN_DB_HOST\")\nAXONN_OTHER\n")

    put(
      dir,
      "ops/baselines/old_names.tsv",
      "# glob\tregex\treason\npackages/*/lib/**\tAXONN_DB_\tthe generated-app contract\n"
    )

    assert [%{line: 2}] = SourceRules.findings(dir, "old_names")
  end

  @tag scenario: "testing/FR-309/S3"
  test "documents and specs are read, an OpenSpec change is not", %{tmp_dir: dir} do
    SourceRules.load()
    put(dir, "docs/agents/guide.md", "read `AXONN_NEW_KNOB`\n")
    put(dir, "openspec/specs/x/spec.md", "the `axonn` schema\n")
    put(dir, "openspec/changes/a/proposal.md", "retires `axonn`\n")
    put(dir, "ops/baselines/old_names.tsv", "")

    assert ["docs/agents/guide.md", "openspec/specs/x/spec.md"] =
             dir |> SourceRules.findings("old_names") |> Enum.map(& &1.file) |> Enum.sort()
  end

  @tag scenario: "testing/FR-919/S1"
  test "a row that covers no line fails the gate", %{tmp_dir: dir} do
    SourceRules.load()
    put(dir, "packages/pkg/lib/pkg.ex", "AXONN_DB_HOST\n")

    put(
      dir,
      "ops/baselines/old_names.tsv",
      "# glob\tregex\treason\npackages/*/lib/**\tAXONN_DB_\tkept\npackages/*/lib/**\tAXONN_GONE\trenamed\n"
    )

    assert [%{file: "ops/baselines/old_names.tsv", line: 3}] =
             SourceRules.findings(dir, "old_names_rows")
  end

  @tag subject: "Ops.Gates.SourceRules.OldNames.window/2/window-rows-fail-past-their-end"
  test "a window row fails the gate once its window has ended", %{tmp_dir: dir} do
    SourceRules.load()

    put(
      dir,
      "ops/baselines/old_names.tsv",
      "# glob\tregex\treason\npackages/*/lib/**\tAXONN_DB_\tkept\npackages/*/lib/**\tAXONN_DB_\twindow: read\n"
    )

    assert [] = SourceRules.OldNames.window(dir, ~D[2026-12-31])

    assert [%{file: "ops/baselines/old_names.tsv", line: 3}] =
             SourceRules.OldNames.window(dir, ~D[2027-01-01])
  end

  @tag subject: "Ops.Gates.SourceRules.OldNames.rules/0/walks-no-ignored-symlink-loop"
  test "an ignored directory linking back to the checkout is not walked" do
    dir = outside_tmp("old-names")
    {_, 0} = System.cmd("git", ["init", "-q"], cd: dir)
    SourceRules.load()
    put(dir, ".gitignore", "tmp/\n")
    put(dir, "packages/pkg/lib/pkg.ex", "AXONN_NEW_KNOB\n")

    for n <- 1..3 do
      File.mkdir_p!(Path.join(dir, "packages/pkg/tmp/t#{n}"))
      File.ln_s!(dir, Path.join(dir, "packages/pkg/tmp/t#{n}/checkout"))
    end

    previous = :erlang.system_flag(:max_heap_size, %{size: 25_000_000, kill: true})
    on_exit(fn -> :erlang.system_flag(:max_heap_size, previous) end)

    {pid, ref} =
      spawn_monitor(fn -> exit({:findings, SourceRules.findings(dir, "old_names")}) end)

    assert_receive {:DOWN, ^ref, :process, ^pid, reason}, 30_000
    assert {:findings, [%{file: "packages/pkg/lib/pkg.ex", line: 1}]} = reason
  end

  defp outside_tmp(prefix) do
    dir = Path.join(System.tmp_dir!(), "#{prefix}-#{System.unique_integer([:positive])}")
    File.mkdir_p!(dir)
    on_exit(fn -> File.rm_rf(dir) end)
    {real, 0} = System.cmd("realpath", [dir])
    String.trim(real)
  end
end
