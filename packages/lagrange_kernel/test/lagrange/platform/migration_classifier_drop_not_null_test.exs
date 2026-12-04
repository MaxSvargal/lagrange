defmodule Lagrange.Platform.MigrationClassifierDropNotNullTest do
  @moduledoc """
  Dropping a column's NOT NULL is additive: a serving release that always
  writes the column keeps working (`deployment/FR-235`).
  """
  # protects: deployment/FR-235
  use ExUnit.Case, async: true

  alias Lagrange.Platform.MigrationClassifier

  @tag subject: "Lagrange.Platform.MigrationClassifier/drop-not-null-is-additive"
  test "dropping a column's NOT NULL is additive" do
    assert {:ok, [%{category: :additive}]} =
             MigrationClassifier.classify(
               migration("ALTER TABLE plans ALTER COLUMN included_tokens DROP NOT NULL")
             )
  end

  @tag subject: "Lagrange.Platform.MigrationClassifier/drop-default-is-unclassifiable"
  test "dropping a column's default stays unclassifiable" do
    assert {:ok, [%{category: :unclassifiable}]} =
             MigrationClassifier.classify(
               migration("ALTER TABLE plans ALTER COLUMN included_tokens DROP DEFAULT")
             )
  end

  @tag subject: "Lagrange.Platform.MigrationClassifier/drop-not-null-then-more-is-unclassifiable"
  test "a DROP NOT NULL followed by another statement stays unclassifiable" do
    assert {:ok, [%{category: :unclassifiable}]} =
             MigrationClassifier.classify(
               migration(
                 "ALTER TABLE plans ALTER COLUMN included_tokens DROP NOT NULL; DROP TABLE plans"
               )
             )
  end

  defp migration(sql) do
    """
    defmodule App.Repo.Migrations.Relax do
      use Ecto.Migration

      def up, do: execute("#{sql}")
      def down, do: :ok
    end
    """
  end
end
