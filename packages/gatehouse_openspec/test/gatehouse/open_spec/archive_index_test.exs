defmodule Gatehouse.OpenSpec.ArchiveIndexTest do
  use ExUnit.Case, async: true
  use ExUnitProperties

  import Gatehouse.OpenSpec.TreeFixture, only: [put: 3, config: 2]

  alias Gatehouse.OpenSpec.ArchiveIndex

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @index "openspec/changes/archive/INDEX.tsv"

  setup %{tmp_dir: root} do
    config(root, [])

    archive(root, "2026-10-01-route-hosts", "fixture-routing", ["fixture-routing/FR-001"], [
      "fixture-routing/FR-000"
    ])

    %{root: root}
  end

  defp archive(root, name, capability, added, modified \\ []) do
    dir = "openspec/changes/archive/#{name}"
    put(root, "#{dir}/.openspec.yaml", "schema: axonn\nlevel: process\n")
    put(root, "#{dir}/proposal.md", "## Why\n\nHosts need\nroutes. More text.\n\n## What\n")

    put(root, "#{dir}/specs/#{capability}/spec.md", """
    ## ADDED Requirements

    #{Enum.map_join(added, "\n", &"### Requirement: `#{&1}` — added\n")}
    ## MODIFIED Requirements

    #{Enum.map_join(modified, "\n", &"### Requirement: `#{&1}` — modified\n")}
    """)
  end

  defp rows(root, id),
    do: root |> ArchiveIndex.render() |> String.split("\n") |> Enum.filter(&(&1 =~ id))

  @tag subject: "verification/FR-075/S1"
  test "a requirement id leads to the change that decided it", %{root: root} do
    archive(root, "2026-10-02-add-billing-ids", "verification", ["fixture-verification/FR-900"])
    ArchiveIndex.write(root)

    assert [row] =
             root
             |> Path.join(@index)
             |> File.read!()
             |> String.split("\n")
             |> Enum.filter(&(&1 =~ "fixture-verification/FR-900"))

    assert String.split(row, "\t") ==
             [
               "2026-10-02",
               "add-billing-ids",
               "process",
               "verification",
               "fixture-verification/FR-900",
               "",
               "",
               "",
               "Hosts need routes."
             ]

    assert [route] = rows(root, "fixture-routing/FR-001")

    assert String.split(route, "\t") |> Enum.slice(4, 2) == [
             "fixture-routing/FR-001",
             "fixture-routing/FR-000"
           ]
  end

  @tag subject: "verification/FR-075/S2"
  test "an archive without its index row fails the check", %{root: root} do
    ArchiveIndex.write(root)
    assert ArchiveIndex.findings(root) == []

    archive(root, "2026-10-03-time-out-routes", "fixture-routing", ["fixture-routing/FR-002"])

    assert [finding] = ArchiveIndex.findings(root)
    assert finding.file == @index
    assert finding.message =~ "2026-10-03-time-out-routes has no row"
    assert finding.message =~ "mix gatehouse.openspec.archive_index --write"

    ArchiveIndex.write(root)
    assert ArchiveIndex.findings(root) == []
  end

  test "a second write leaves the index unchanged", %{root: root} do
    ArchiveIndex.write(root)
    first = File.read!(Path.join(root, @index))
    ArchiveIndex.write(root)
    assert File.read!(Path.join(root, @index)) == first
  end

  test "no archive directory finds nothing", %{tmp_dir: root} do
    File.rm_rf!(Path.join(root, "openspec"))
    assert ArchiveIndex.findings(root) == []
  end

  property "every added id appears in exactly one row's added column", %{tmp_dir: root} do
    check all(
            changes <-
              uniq_list_of(
                {string(:alphanumeric, min_length: 1, max_length: 8),
                 uniq_list_of(integer(1..999), max_length: 4)},
                uniq_fun: &String.downcase(elem(&1, 0)),
                min_length: 1,
                max_length: 6
              ),
            max_runs: 30
          ) do
      run = Path.join(root, "run#{System.unique_integer([:positive])}")
      config(run, [])

      {_, changes} =
        Enum.reduce(changes, {MapSet.new(), []}, fn {name, numbers}, {seen, acc} ->
          ids = numbers |> Enum.map(&"cap/FR-#{&1}") |> Enum.reject(&MapSet.member?(seen, &1))
          {MapSet.union(seen, MapSet.new(ids)), [{name, ids} | acc]}
        end)

      # Only the delta the added column reads: a run's other fixture files
      # tripled its writes, and on a loaded disk 30 runs outlasted the timeout.
      for {name, ids} <- changes do
        put(
          run,
          "openspec/changes/archive/2026-10-01-#{String.downcase(name)}/specs/cap/spec.md",
          """
          ## ADDED Requirements

          #{Enum.map_join(ids, "\n", &"### Requirement: `#{&1}` — added\n")}
          """
        )
      end

      added =
        run
        |> ArchiveIndex.render()
        |> String.split("\n", trim: true)
        |> Enum.drop(1)
        |> Enum.flat_map(
          &(&1
            |> String.split("\t")
            |> Enum.at(4)
            |> String.split(",", trim: true))
        )

      assert Enum.sort(added) == changes |> Enum.flat_map(&elem(&1, 1)) |> Enum.sort()
    end
  end
end
