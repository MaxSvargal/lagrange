defmodule Lagrange.Hosting.SeparateVersionsTest do
  @moduledoc "Two codegens in one second still migrate (`agents/FR-097`)."
  use ExUnit.Case, async: true

  alias Lagrange.Hosting.Schema

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp write(dir, name, mtime) do
    path = Path.join([dir, Schema.migrations_path(), name])
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, "")
    File.touch!(path, mtime)
  end

  @tag subject: "Lagrange.Hosting.Schema/separate-versions-renames-the-newer"
  test "the newer of two files sharing a version takes the next free second", %{tmp_dir: dir} do
    write(dir, "20261018231346_initial.exs", 1_000)
    write(dir, "20261018231346_run_01a15149_1.exs", 2_000)
    write(dir, "20261018231347_other.exs", 1_500)
    write(dir, "20261018235959_edge.exs", 1_000)
    write(dir, "20261018235959_edge_again.exs", 1_100)

    assert Schema.separate_versions(dir) == [
             {"20261018231346_run_01a15149_1.exs", "20261018231348_run_01a15149_1.exs"},
             {"20261018235959_edge_again.exs", "20261019000000_edge_again.exs"}
           ]

    assert Schema.migrations(dir) == [
             "20261018231346_initial.exs",
             "20261018231347_other.exs",
             "20261018231348_run_01a15149_1.exs",
             "20261018235959_edge.exs",
             "20261019000000_edge_again.exs"
           ]
  end

  @tag subject: "Lagrange.Hosting.Schema/separate-versions-keeps-distinct"
  test "distinct versions are left alone", %{tmp_dir: dir} do
    write(dir, "20261018231346_initial.exs", 1_000)
    write(dir, "20261018231347_next.exs", 1_000)

    assert Schema.separate_versions(dir) == []
  end
end
