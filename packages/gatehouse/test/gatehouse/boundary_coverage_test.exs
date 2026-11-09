defmodule Gatehouse.BoundaryCoverageTest do
  use ExUnit.Case, async: true

  alias Gatehouse.BoundaryCoverage

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @covered "defmodule C.MixProject do\n  def project, do: [compilers: [:boundary | Mix.compilers()]]\nend\n"
  @bare "defmodule B.MixProject do\n  def project, do: [app: :b]\nend\n"

  defp tree(dir, projects, exemptions) do
    File.write!(
      Path.join(dir, ".gatehouse.exs"),
      ~s([boundary: [exemptions: "exempt.tsv", roots: "{apps,packages}/*"]])
    )

    File.write!(Path.join(dir, "exempt.tsv"), "# header\n" <> exemptions)

    for {path, mix} <- projects do
      File.mkdir_p!(Path.join(dir, path <> "/lib"))
      File.write!(Path.join(dir, path <> "/mix.exs"), mix)
    end

    dir
  end

  @tag scenario: "verification/FR-090/S1"
  test "a project with no compiler and no exemption fails by name", %{tmp_dir: dir} do
    tree(dir, [{"apps/good", @covered}, {"apps/bad", @bare}, {"packages/also", @bare}], "")

    assert {:error, report} = BoundaryCoverage.verdict(dir)
    assert report =~ "apps/bad"
    assert report =~ "packages/also"
    refute report =~ "apps/good"
  end

  @tag scenario: "verification/FR-090/S1"
  test "exemptions with a reason, exact or globbed, cover a project", %{tmp_dir: dir} do
    tree(
      dir,
      [{"apps/bad", @bare}, {"ops", @bare}, {"spikes/one", @bare}, {"spikes/two", @bare}],
      "apps/bad\tlater\nops\ttooling\nspikes/*\tthrowaway\n"
    )

    assert {:ok, _} = BoundaryCoverage.verdict(dir)
  end

  @tag scenario: "verification/FR-090/S2"
  test "an exemption without a reason fails and leaves the project uncovered", %{tmp_dir: dir} do
    tree(dir, [{"apps/bad", @bare}], "apps/bad\t\n")

    assert {:error, report} = BoundaryCoverage.verdict(dir)
    assert report =~ "no reason"
    assert report =~ "no exemption row"
  end

  @tag scenario: "verification/FR-090/S3"
  test "an exemption for a covered project fails as stale", %{tmp_dir: dir} do
    tree(dir, [{"apps/good", @covered}], "apps/good\tnot needed\n")

    assert {:error, report} = BoundaryCoverage.verdict(dir)
    assert report =~ "stale"
    assert report =~ "apps/good"
  end

  test "a directory without lib is not a project", %{tmp_dir: dir} do
    tree(dir, [], "")
    File.mkdir_p!(Path.join(dir, "apps/nolib"))
    File.write!(Path.join(dir, "apps/nolib/mix.exs"), @bare)

    assert {:ok, _} = BoundaryCoverage.verdict(dir)
  end
end
