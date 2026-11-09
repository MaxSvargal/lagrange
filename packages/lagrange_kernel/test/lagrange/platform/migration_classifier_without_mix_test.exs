defmodule Lagrange.Platform.MigrationClassifierWithoutMixTest do
  @moduledoc """
  The classifier reads a migration on a node that has no Mix, which is what
  a release is.

  OBSERVED 2026-09-21 on production: `Sourceror.to_string/1` asks
  `Mix.Tasks.Format` for the project's `locals_without_parens`, the release
  carries no Mix, and the release died in its migrate phase with
  `module Mix.Tasks.Format is not available`. Every test node has Mix, so no
  test saw it. This one takes Mix's `ebin` off the code path and unloads the
  formatter task for the length of one classification.
  """
  # guards: bd403e238, migration classification needs Mix, which a release does not carry
  # Sync: node_global -- each case takes Mix off the code path, which every process of the node shares.
  use ExUnit.Case, async: false

  alias Lagrange.Platform.MigrationClassifier

  @tag subject:
         "Lagrange.Platform.MigrationClassifier/drop-classified-quoted-written-mix-unavailable"
  test "a drop is classified and quoted as written, with Mix unavailable" do
    assert {:ok, [%{category: :drop, statement: "drop table(:widgets)"}]} =
             without_mix(fn ->
               MigrationClassifier.classify(~S"""
               defmodule App.Repo.Migrations.Drop do
                 use Ecto.Migration

                 def change do
                   drop table(:widgets)
                 end
               end
               """)
             end)
  end

  @tag subject:
         "Lagrange.Platform.MigrationClassifier/removed-column-keeps-parenless-form-mix-unavailable"
  test "a removed column keeps its parenless form, with Mix unavailable" do
    assert {:ok, [%{category: :drop, statement: "remove :legacy_name"}]} =
             without_mix(fn ->
               MigrationClassifier.classify(~S"""
               defmodule App.Repo.Migrations.Remove do
                 use Ecto.Migration

                 def change do
                   alter table(:widgets) do
                     remove :legacy_name
                   end
                 end
               end
               """)
             end)
  end

  defp without_mix(fun) do
    ebin = :code.lib_dir(:mix) |> Path.join("ebin") |> String.to_charlist()
    :code.del_path(ebin)
    :code.purge(Mix.Tasks.Format)
    :code.delete(Mix.Tasks.Format)
    :code.purge(Mix.Tasks.Format)

    try do
      refute Code.ensure_loaded?(Mix.Tasks.Format)
      fun.()
    after
      :code.add_patha(ebin)
    end
  end
end
