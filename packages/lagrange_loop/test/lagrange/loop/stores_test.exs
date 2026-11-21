defmodule Lagrange.Loop.StoresTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: true

  @tag scenario: "coding-loop/FR-705/S1"
  test "the shipped stores are listed with their class, writer, readers, retention and merge",
       %{tmp_dir: root} do
    {:ok, rows} =
      Gatehouse.Store.rows(root,
        config: [extensions: [Gatehouse.OpenSpec, Lagrange.Loop.Config]]
      )

    by = fn match -> Enum.find(rows, &(&1.path =~ match)) end

    assert %{class: "telemetry"} = by.("events.jsonl")
    assert %{class: "run", path: "table:ledger_entries"} = by.("ledger_entries")
    assert %{class: "truth", merge: "union"} = by.("openspec/lessons.tsv")
    assert %{class: "local"} = by.("hosts.json")

    for row <- rows, field <- [:writer, :readers, :retention, :merge] do
      assert row[field] != "", "store #{row.id} has no #{field}"
    end

    assert Gatehouse.Store.check(root, rows, sources: []) == []
  end
end
