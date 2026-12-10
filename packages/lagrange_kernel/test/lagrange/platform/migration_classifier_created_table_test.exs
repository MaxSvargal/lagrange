defmodule Lagrange.Platform.MigrationClassifierCreatedTableTest do
  @moduledoc """
  `modify` inside `alter table` and `create constraint` on a table the same
  migration created earlier are additive; on any other table they keep their
  category (`deployment/FR-2310`).
  """
  # protects: a generated versions table with a later foreign key is not refused, and a modify of a live column is never waved through
  use ExUnit.Case, async: true

  alias Lagrange.Platform.MigrationClassifier

  @create_versions ~S|create table(:widgets_versions, primary_key: false) do add :id, :uuid, primary_key: true; add :version_source_id, :uuid end|
  @create_widgets ~S|create table(:widgets, primary_key: false) do add :id, :uuid, primary_key: true end|
  @modify ~S|alter table(:widgets_versions) do modify :version_source_id, references(:widgets, type: :uuid) end|
  @constraint ~S|create constraint(:widgets_versions, :positive, check: "id IS NOT NULL")|

  defp categories(body, form \\ "up") do
    source = """
    defmodule App.Repo.Migrations.Case do
      use Ecto.Migration

      def #{form} do
        #{body}
      end
    end
    """

    assert {:ok, ops} = MigrationClassifier.classify(source)
    Enum.map(ops, & &1.category)
  end

  @tag subject: "Lagrange.Platform.MigrationClassifier/modify-on-created-table-additive"
  test "modify and a constraint on a table created earlier in the migration are additive" do
    for form <- ["up", "change"] do
      assert categories("#{@create_versions}\n#{@create_widgets}\n#{@modify}", form) ==
               [:additive, :additive, :additive]

      assert categories("#{@create_versions}\n#{@constraint}", form) == [:additive, :additive]
    end
  end

  @tag subject: "Lagrange.Platform.MigrationClassifier/modify-on-existing-table-narrow-type"
  test "the same operations on a table the migration did not create keep their category" do
    assert categories(@modify) == [:narrow_type]
    assert categories(@constraint) == [:unclassifiable]

    assert categories("#{@create_widgets}\n#{@modify}") == [:additive, :narrow_type]
    assert categories("#{@create_widgets}\n#{@constraint}") == [:additive, :unclassifiable]
  end

  @tag subject: "Lagrange.Platform.MigrationClassifier/modify-order-and-guards"
  test "a table created after the alter, by create_if_not_exists, or in another schema does not count" do
    assert categories("#{@modify}\n#{@create_versions}") == [:narrow_type, :additive]

    assert categories(
             "create_if_not_exists table(:widgets_versions) do add :id, :uuid end\n#{@modify}"
           ) == [:additive, :narrow_type]

    assert categories("""
           create table(:widgets_versions, prefix: "other") do add :id, :uuid end
           #{@modify}
           """) == [:additive, :narrow_type]

    assert categories("""
           #{@create_versions}
           alter table(:widgets_versions, prefix: "other") do modify :id, :text end
           """) == [:additive, :narrow_type]
  end

  @tag subject: "Lagrange.Platform.MigrationClassifier/remove-on-created-table-stays-drop"
  test "remove on a created table stays a drop, and only the modify of a mixed alter is admitted" do
    assert categories("""
           #{@create_versions}
           alter table(:widgets_versions) do
             remove :version_source_id
             modify :id, :text
             add :note, :text
           end
           """) == [:additive, :drop, :additive, :additive]
  end
end
