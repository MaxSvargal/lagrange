defmodule Lagrange.Platform.MigrationClassifierRowLevelSecurityTest do
  @moduledoc """
  Row level security on a table the same migration creates is additive; the same
  statements on an existing table, and anything that loosens or removes them, are
  not (`deployment/FR-383`).
  """
  # protects: a new tenant table is never labelled a contraction, and an access change on a live table is never waved through
  use ExUnit.Case, async: true

  alias Lagrange.Platform.MigrationClassifier

  @create ~S|create table(:widgets, primary_key: false) do add :id, :uuid, primary_key: true end|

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

  defp execute(sql), do: ~s|execute ~S"""\n#{sql}\n"""|

  @additive [
    "ALTER TABLE widgets ENABLE ROW LEVEL SECURITY",
    "alter table widgets force row level security;",
    ~s|ALTER TABLE "public"."widgets" ENABLE ROW LEVEL SECURITY|,
    "CREATE POLICY tenant_isolation ON widgets USING (tenant_id = current_setting('app.tenant_id')::uuid)",
    "CREATE POLICY p ON public.widgets FOR SELECT USING (true)"
  ]

  @tag subject: "Lagrange.Platform.MigrationClassifier/rls-on-created-table-additive"
  test "row level security on a table created earlier in the migration is additive" do
    for sql <- @additive, form <- ["up", "change"] do
      assert categories("#{@create}\n#{execute(sql)}", form) == [:additive, :additive],
             "#{form}: #{sql}"
    end
  end

  @tag subject: "Lagrange.Platform.MigrationClassifier/rls-on-existing-table-unclassifiable"
  test "the same statements on a table the migration did not create stay unclassifiable" do
    for sql <- @additive do
      assert categories(execute(sql)) == [:unclassifiable], sql

      assert categories("#{@create |> String.replace("widgets", "other")}\n#{execute(sql)}") ==
               [:additive, :unclassifiable],
             sql
    end
  end

  @tag subject:
         "Lagrange.Platform.MigrationClassifier/rls-before-create-or-if-not-exists-unclassifiable"
  test "a statement before the create, or after a create that may not create, is not additive" do
    sql = hd(@additive)

    assert categories("#{execute(sql)}\n#{@create}") == [:unclassifiable, :additive]

    assert categories(
             "create_if_not_exists table(:widgets) do add :id, :uuid end\n#{execute(sql)}"
           ) ==
             [:additive, :unclassifiable]
  end

  @tag subject: "Lagrange.Platform.MigrationClassifier/rls-removal-and-extras-not-additive"
  test "removing or relaxing row level security, and a second statement, are not additive" do
    for sql <- [
          "ALTER TABLE widgets DISABLE ROW LEVEL SECURITY",
          "ALTER TABLE widgets NO FORCE ROW LEVEL SECURITY",
          "DROP POLICY tenant_isolation ON widgets",
          "ALTER POLICY tenant_isolation ON widgets USING (true)",
          "ALTER TABLE widgets ENABLE ROW LEVEL SECURITY; DROP TABLE other",
          "CREATE POLICY p ON widgets USING (true); DROP TABLE other"
        ] do
      assert categories("#{@create}\n#{execute(sql)}") == [:additive, :unclassifiable], sql
    end

    assert categories("#{@create}\nexecute(some_sql())") == [:additive, :unclassifiable]
  end
end
