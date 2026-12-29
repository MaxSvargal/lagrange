defmodule Lagrange.Platform.MigrationClassifierPartitionTest do
  @moduledoc """
  A partition of a table the same migration creates, with its row level
  security, is additive; a partition of any other table is not
  (`deployment/FR-9341`).
  """
  # protects: a generated partitioned ledger is not refused, and a partition of a live table is never waved through
  use ExUnit.Case, async: true

  alias Lagrange.Platform.MigrationClassifier

  @fixture Path.expand("../../fixtures/migrations/partitioned_ledger.exs", __DIR__)
  @create ~S|create table(:moves, primary_key: false, options: "PARTITION BY RANGE (period)") do add :id, :uuid; add :period, :date end|
  @create_other String.replace(@create, "moves", "other")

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
  defp do_block(sql), do: "DO $$\nBEGIN\n#{sql}\nEND\n$$"

  @policy """
  DROP POLICY IF EXISTS tenant_isolation ON moves_y2020;
  ALTER TABLE moves_y2020 ENABLE ROW LEVEL SECURITY;
  ALTER TABLE moves_y2020 FORCE ROW LEVEL SECURITY;
  CREATE POLICY tenant_isolation ON moves_y2020
    USING (tenant_id = nullif(current_setting('app.tenant_id', true), '')::uuid)
  ;
  """

  @additive [
    "CREATE TABLE moves_default PARTITION OF moves DEFAULT",
    "create table if not exists moves_y2020 partition of moves for values from ('2020-01-01') to ('2021-01-01');",
    ~s|CREATE TABLE "public"."moves_a" PARTITION OF public.moves FOR VALUES IN ('a', 'b')|,
    "CREATE TABLE moves_h0 PARTITION OF moves FOR VALUES WITH (MODULUS 4, REMAINDER 0)",
    "DO $$\nBEGIN\nCREATE TABLE IF NOT EXISTS moves_y2020 PARTITION OF moves FOR VALUES FROM ('2020-01-01') TO ('2021-01-01');\n#{@policy}\nEND\n$$",
    "DO $$ BEGIN CREATE TABLE moves_default PARTITION OF moves DEFAULT; ALTER TABLE moves ENABLE ROW LEVEL SECURITY; END $$;"
  ]

  @tag scenario: "deployment/FR-9341/S1"
  @tag subject: [
         "deployment/FR-9341/S1",
         "Lagrange.Platform.MigrationClassifier/partition-of-created-table-additive"
       ]
  test "a partition of a table created earlier in the migration is additive" do
    for sql <- @additive, form <- ["up", "change"] do
      assert categories("#{@create}\n#{execute(sql)}", form) == [:additive, :additive],
             "#{form}: #{sql}"
    end
  end

  @tag scenario: "deployment/FR-9341/S3"
  @tag subject: [
         "deployment/FR-9341/S3",
         "Lagrange.Platform.MigrationClassifier/partition-counts-as-created"
       ]
  test "a partition made earlier counts as created: attach and row level security on it" do
    assert categories("""
           #{@create}
           #{execute("CREATE TABLE moves_y2020 PARTITION OF moves FOR VALUES FROM ('2020-01-01') TO ('2021-01-01')")}
           #{execute("ALTER TABLE moves_y2020 ENABLE ROW LEVEL SECURITY")}
           """) == [:additive, :additive, :additive]

    assert categories("""
           #{@create}
           #{String.replace(@create, "moves,", "moves_old,")}
           #{execute("ALTER TABLE moves ATTACH PARTITION moves_old DEFAULT")}
           """) == [:additive, :additive, :additive]
  end

  @tag scenario: "deployment/FR-9341/S2"
  @tag subject: [
         "deployment/FR-9341/S2",
         "Lagrange.Platform.MigrationClassifier/partition-generated-ledger-additive"
       ]
  test "the generated partitioned ledger migration is additive throughout" do
    assert {:ok, ops} = @fixture |> File.read!() |> MigrationClassifier.classify()
    assert Enum.reject(ops, &(&1.category == :additive)) == []
    assert Enum.any?(ops, &(&1.statement =~ "PARTITION OF inventory_stock_demand_movements"))
  end

  @tag scenario: "deployment/FR-9341/S4"
  @tag subject: [
         "deployment/FR-9341/S4",
         "Lagrange.Platform.MigrationClassifier/partition-of-existing-table-unclassifiable"
       ]
  test "a partition of a table the migration did not create, or before its create, stays unclassifiable" do
    for sql <- @additive do
      assert categories(execute(sql)) == [:unclassifiable], sql
      assert categories("#{@create_other}\n#{execute(sql)}") == [:additive, :unclassifiable], sql
      assert categories("#{execute(sql)}\n#{@create}") == [:unclassifiable, :additive], sql

      assert categories(
               "create_if_not_exists table(:moves) do add :id, :uuid end\n#{execute(sql)}"
             ) ==
               [:additive, :unclassifiable],
             sql
    end

    for sql <- [
          "ALTER TABLE moves ATTACH PARTITION live DEFAULT",
          "ALTER TABLE other ATTACH PARTITION moves DEFAULT"
        ] do
      assert categories("#{@create}\n#{execute(sql)}") == [:additive, :unclassifiable], sql
    end
  end

  @tag scenario: "deployment/FR-9341/S5"
  @tag subject: [
         "deployment/FR-9341/S5",
         "Lagrange.Platform.MigrationClassifier/partition-block-extras-unclassifiable"
       ]
  test "a block holding anything else, or no partition, stays unclassifiable" do
    partition = "CREATE TABLE moves_default PARTITION OF moves DEFAULT;"

    for sql <- [
          "#{partition}\nDROP TABLE other;",
          "#{partition}\nDROP POLICY IF EXISTS tenant_isolation ON moves;",
          "#{partition}\nDROP POLICY tenant_isolation ON moves_default;",
          "#{partition}\nALTER TABLE moves_default DISABLE ROW LEVEL SECURITY;",
          "#{partition}\nALTER TABLE moves DETACH PARTITION moves_default;",
          "#{partition}\nALTER TABLE live ENABLE ROW LEVEL SECURITY;",
          "#{partition}\nIF true THEN DROP TABLE other; END IF;",
          "#{partition}\nEXECUTE $q$DROP TABLE other$q$;",
          "ALTER TABLE moves ENABLE ROW LEVEL SECURITY;\nALTER TABLE moves FORCE ROW LEVEL SECURITY;"
        ],
        wrap <- [& &1, &do_block/1] do
      assert categories("#{@create}\n#{execute(wrap.(sql))}") == [:additive, :unclassifiable],
             sql
    end
  end
end
