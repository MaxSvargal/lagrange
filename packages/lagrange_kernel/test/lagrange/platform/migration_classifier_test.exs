defmodule Lagrange.Platform.MigrationClassifierTest do
  @moduledoc """
  The classifier reads a guarded `CREATE EXTENSION` as additive
  (`deployment/FR-072`).
  """
  # protects: deployment/FR-072
  use ExUnit.Case, async: true

  alias Lagrange.Platform.MigrationClassifier

  @tag scenario: "deployment/FR-072/S6"
  @tag subject: "deployment/FR-072/S6/a-publish-applies-the-guarded-extension"
  test "a guarded extension is additive" do
    assert {:ok, [%{category: :additive}]} =
             MigrationClassifier.classify(migration("IF NOT EXISTS "))
  end

  @tag subject: "Lagrange.Platform.MigrationClassifier/unguarded-extension-is-unclassifiable"
  test "an unguarded extension is unclassifiable" do
    assert {:ok, [%{category: :unclassifiable}]} = MigrationClassifier.classify(migration(""))
  end

  defp migration(guard) do
    """
    defmodule App.Repo.Migrations.AddVector do
      use Ecto.Migration

      def up, do: execute("CREATE EXTENSION #{guard}vector")
      def down, do: :ok
    end
    """
  end
end
