defmodule Gatehouse.OpenSpec.ArchiveBatchMoveTest do
  # protects: verification/FR-10637 a batch is replayed in the order that wrote its specs
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.Archive
  alias Gatehouse.Readonly

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @spec_path "openspec/specs/orders/spec.md"

  defp requirement(id, text) do
    """
    ### Requirement: `fixture-orders/#{id}` - an order rule

    The order SHALL #{text}.

    #### Scenario: it holds {#fixture-orders/#{id}/S1}
    - **WHEN** an order is paid
    - **THEN** the rule holds

    """
  end

  defp delta(verb, id, text), do: "## #{verb} Requirements\n\n" <> requirement(id, text)

  # The changes of `deltas`, open on `main` or only on the branch `work`.
  defp repo!(root, deltas, opened_on) do
    readonly = ["openspec/changes/*/contract.yaml", "openspec/specs/**"]

    put(
      root,
      ".gatehouse.exs",
      inspect(extensions: [Gatehouse.OpenSpec], openspec: [], readonly: readonly)
    )

    living = "# orders\n\n## Purpose\n\nOrders settle.\n\n## Requirements\n\n"
    put(root, @spec_path, living <> requirement("FR-001", "settle"))
    put(root, "openspec/changes/archive/.keep", "")
    git_init(root)
    if opened_on == "work", do: commit(root, "base")
    if opened_on == "work", do: git(root, ~w(checkout -q -b work))

    for {name, delta} <- deltas do
      change(root, name, %{
        "proposal.md" => "## Why\n\nShip.\n\n## What Changes\n\n- Ship.\n",
        "tasks.md" => "## 1. Work\n\n- [x] 1.1 Ship\n",
        "specs/orders/spec.md" => delta
      })
    end

    commit(root, "open the changes")
    if opened_on == "main", do: git(root, ~w(checkout -q -b work))
  end

  defp archive!(root, names),
    do: for(name <- names, do: :ok = Archive.run(root, name, validate: false))

  defp readonly(root), do: Readonly.run(root, base: "main", actor: :agent)

  # Archived in this order, which is not the order of their names.
  @batch [
    {"z-adds", :added, "FR-002", "ship"},
    {"m-adds", :added, "FR-003", "close"},
    {"k-edits", :modified, "FR-001", "settle at noon"},
    {"b-edits", :modified, "FR-001", "settle at night"},
    {"a-edits", :modified, "FR-002", "ship at once"}
  ]

  for {opened_on, scenario} <- [{"main", "S1"}, {"work", "S2"}] do
    @tag scenario: ["verification/FR-10637/S1", "verification/FR-10637/S2"]
    test "a batch archived out of name order passes, its changes opened on #{opened_on}",
         %{tmp_dir: root} do
      deltas =
        for {name, verb, id, text} <- @batch,
            do: {name, delta(verb |> to_string() |> String.upcase(), id, text)}

      repo!(root, deltas, unquote(opened_on))
      archive!(root, for({name, _} <- deltas, do: name))
      written = File.read!(Path.join(root, @spec_path))
      assert written =~ ~r/settle at night.*ship at once.*close/s

      git(root, ~w(add -A))
      assert readonly(root) == :ok

      put(root, @spec_path, String.replace(written, "SHALL close", "MAY close"))
      git(root, ~w(add -A))
      assert {:error, text} = readonly(root)
      assert text =~ "#{@spec_path}: modified"

      put(root, @spec_path, written)
      commit(root, "archive the batch")
      assert readonly(root) == :ok

      put(root, @spec_path, String.replace(written, "SHALL close", "MAY close"))
      git(root, ~w(add -A))
      git(root, ~w(commit -q --no-verify --amend --no-edit))
      assert {:error, text} = readonly(root)
      assert text =~ "#{@spec_path}: modified"
    end
  end

  @tag scenario: "verification/FR-9202/S3"
  test "a file the archive commit deletes in an open change does not count it as archived",
       %{tmp_dir: root} do
    repo!(
      root,
      [{"c", delta("ADDED", "FR-002", "ship")}, {"d", delta("ADDED", "FR-003", "close")}],
      "work"
    )

    put(root, "openspec/changes/d/notes.md", "A note.\n")
    commit(root, "a note")
    archive!(root, ["c"])
    File.rm!(Path.join(root, "openspec/changes/d/notes.md"))
    commit(root, "archive c")

    said = ExUnit.CaptureIO.capture_io(fn -> assert readonly(root) == :ok end)
    assert said =~ "replaying the archive of c, 1 of 1"
  end
end
