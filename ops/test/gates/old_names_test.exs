defmodule Ops.Gates.OldNamesTest do
  @moduledoc "`testing/FR-309`, `deployment/FR-123`: the framework tree names no old product outside its allowlist, and no package reads an old variable."
  use ExUnit.Case, async: true

  alias Ops.Gates.SourceRules

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    {_, 0} = System.cmd("git", ["init", "-b", "main", "-q"], cd: dir)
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
  test "a window row fails the gate once its own end date has passed", %{tmp_dir: dir} do
    SourceRules.load()

    put(
      dir,
      "ops/baselines/old_names.tsv",
      "# glob\tregex\treason\towner\tuntil\n" <>
        "packages/*/lib/**\tAXONN_DB_\tkept\n" <>
        "packages/*/lib/**\tAXONN_DB_\twindow: read\ta-change\t2026-12-31\n" <>
        "packages/*/lib/**\tAXONN_DB_\twindow: read later\ta-change\t2027-06-30\n"
    )

    assert [] = SourceRules.OldNames.window(dir, ~D[2026-12-31])

    assert [%{file: "ops/baselines/old_names.tsv", line: 3, message: message}] =
             SourceRules.OldNames.window(dir, ~D[2027-01-01])

    assert message =~ "ended on 2026-12-31"
    assert message =~ "a-change"
  end

  describe "deployment/FR-123/S1" do
    @describetag scenario: "deployment/FR-123/S1"

    @tag subject: "deployment/FR-123/S1"
    test "a read under a row that excuses the old name fails, with its file and line", %{
      tmp_dir: dir
    } do
      SourceRules.load()
      put(dir, "packages/pkg/lib/pkg.ex", "x = 1\nSystem.get_env(\"AXONN_KNOB\")\n")
      put(dir, "ops/baselines/old_names.tsv", "packages/**\tAXONN_\twindow: read\n")

      assert [] = SourceRules.findings(dir, "old_names")

      assert [%{file: "packages/pkg/lib/pkg.ex", line: 2, message: message}] =
               SourceRules.findings(dir, "old_names_read")

      assert message =~ "LAGRANGE_"
    end

    @tag subject: "deployment/FR-123/S1/a-prefix-a-package-builds-its-reads-from"
    test "a prefix a package builds its reads from fails too", %{tmp_dir: dir} do
      SourceRules.load()
      put(dir, "packages/pkg/priv/bin/run.sh", "echo \"${AXONN_ROOT}\"\n")
      put(dir, "packages/pkg/config/config.exs", "System.get_env(\"AXONN_\" <> name)\n")
      put(dir, "packages/pkg/mix.exs", "System.get_env(\"AXONN_COMMIT\")\n")

      assert [
               "packages/pkg/config/config.exs",
               "packages/pkg/mix.exs",
               "packages/pkg/priv/bin/run.sh"
             ] =
               dir |> SourceRules.findings("old_names_read") |> Enum.map(& &1.file) |> Enum.sort()
    end

    @tag subject: "deployment/FR-123/S1/a-hosting-file-a-test-and-a-line-a-row-s"
    test "a hosting file, a test and a line a row says reads nothing pass", %{tmp_dir: dir} do
      SourceRules.load()
      put(dir, "packages/lagrange_hosting/lib/credentials.ex", "AXONN_DB_HOST=1\n")
      put(dir, "packages/pkg/test/pkg_test.exs", "AXONN_KNOB\n")
      put(dir, "packages/pkg/lib/upgrade.ex", "~r/^AXONN_/\n")

      put(
        dir,
        "ops/baselines/old_names.tsv",
        "packages/pkg/lib/upgrade.ex\tAXONN_\tnot a read: rewrites a product's old names\n"
      )

      assert [] = SourceRules.findings(dir, "old_names_read")
    end
  end

  @tag subject: "deployment/FR-123/S1/a-row-that-reads-nothing-can-still-end"
  test "a window row that says it reads nothing covers the line until it ends", %{tmp_dir: dir} do
    SourceRules.load()
    put(dir, "packages/pkg/lib/upgrade.ex", "~r/^AXONN_/\n")

    put(
      dir,
      "ops/baselines/old_names.tsv",
      "packages/pkg/lib/upgrade.ex\tAXONN\twindow: not a read: rewrites old names\ta-change\t2026-12-31\n"
    )

    assert [] = SourceRules.findings(dir, "old_names_read")
    assert [] = SourceRules.findings(dir, "old_names_window_rows")
    assert [] = Ops.Gates.SourceRules.OldNames.window(dir, ~D[2026-12-31])
    assert [%{line: 1}] = Ops.Gates.SourceRules.OldNames.window(dir, ~D[2027-01-01])
  end

  @tag subject: "Ops.Gates.SourceRules.OldNames/window-rows-name-an-owner-and-no-variable"
  test "a window row needs an owner and names no variable", %{tmp_dir: dir} do
    SourceRules.load()

    put(
      dir,
      "ops/baselines/old_names.tsv",
      "# glob\tregex\treason\towner\tuntil\n" <>
        "packages/**\t_axonn_x\twindow: read\ta-change\t2026-12-31\n" <>
        "packages/**\t_axonn_y\twindow: read\t\t2026-12-31\n" <>
        "packages/**\tAXONN_Z\twindow: read\ta-change\t2026-12-31\n" <>
        "packages/**\tAXONN_Z\tthe contract\n" <>
        "packages/**\t_axonn_w\twindow: read\ta-change\n" <>
        "packages/**\t_axonn_v\twindow: read\ta-change\tsoon\n"
    )

    assert [
             %{line: 3, message: unowned},
             %{line: 4, message: variable},
             %{line: 6, message: undated},
             %{line: 7, message: not_a_date}
           ] = dir |> SourceRules.findings("old_names_window_rows") |> Enum.sort_by(& &1.line)

    assert unowned =~ "names no owner"
    assert variable =~ "names a variable"
    assert undated =~ "names no end date"
    assert not_a_date =~ "`soon`, which is not a date"
  end

  @tag subject: "Ops.Gates.SourceRules.OldNames.rules/0/walks-no-ignored-symlink-loop"
  @tag scenario: "testing/FR-1359/S1"
  test "a fixture row in a package is refused", %{tmp_dir: dir} do
    SourceRules.load()

    put(
      dir,
      "ops/baselines/old_names.tsv",
      "packages/pkg/test/**\taxonn\ttest fixture: a sample name\n" <>
        "packages/pkg/test/**\taxonn\ttest fixture: persisted: not a prefix\n"
    )

    assert [%{file: "ops/baselines/old_names.tsv", line: 1, message: message}, %{line: 2}] =
             dir |> SourceRules.findings("old_names_package_rows") |> Enum.sort_by(& &1.line)

    assert message =~ "testing/FR-1359"
  end

  @tag scenario: "testing/FR-1359/S2"
  test "a kept reason in a package and any reason outside one pass", %{tmp_dir: dir} do
    SourceRules.load()

    put(
      dir,
      "ops/baselines/old_names.tsv",
      "packages/pkg/priv/repo/migrations/**\taxonn\tpersisted: migrations already run\n" <>
        "{packages,ops}/**\torganization\tupgrade: notes\n" <>
        "docs/**\taxonn\treference: a worked example\n"
    )

    assert [] = SourceRules.findings(dir, "old_names_package_rows")
  end

  test "an ignored directory linking back to the checkout is not walked" do
    dir = outside_tmp("old-names")
    {_, 0} = System.cmd("git", ["init", "-b", "main", "-q"], cd: dir)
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
