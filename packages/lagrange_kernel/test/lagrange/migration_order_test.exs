defmodule Lagrange.Platform.MigrationOrderTest do
  @moduledoc """
  The migrations `mix lagrange.codegen` writes for a new tenant document run
  from an empty database and roll back, and `mix lagrange.migrations.check`
  names a file whose foreign key comes before the key it points at.
  """
  # protects: platform/FR-330, deployment/FR-235
  # Sync: node_global -- ash.codegen reruns the compile task.
  use Lagrange.Platform.DataCase, async: false

  alias Lagrange.Platform.{MigrationOrder, TestRepo}
  alias Mix.Tasks.Lagrange.Codegen

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @documents ~S"""
  defmodule Lagrange.Platform.MigrationOrderTest.Bom do
    use Ash.Resource,
      domain: Lagrange.Platform.MigrationOrderTest.Documents,
      data_layer: AshPostgres.DataLayer

    postgres do
      table "order_boms"
      repo Lagrange.Platform.TestRepo

      custom_indexes do
        index [:tenant_id, :id], unique: true, concurrently: true, name: "order_boms_key"
      end
    end

    attributes do
      uuid_primary_key :id
      attribute :tenant_id, :uuid, allow_nil?: false
    end
  end

  defmodule Lagrange.Platform.MigrationOrderTest.BomLine do
    use Ash.Resource,
      domain: Lagrange.Platform.MigrationOrderTest.Documents,
      data_layer: AshPostgres.DataLayer

    postgres do
      table "order_bom_lines"
      repo Lagrange.Platform.TestRepo

      references do
        reference :bom, match_with: [tenant_id: :tenant_id], match_type: :full
      end
    end

    attributes do
      uuid_primary_key :id
      attribute :tenant_id, :uuid, allow_nil?: false
    end

    relationships do
      belongs_to :bom, Lagrange.Platform.MigrationOrderTest.Bom, allow_nil?: false
    end
  end

  defmodule Lagrange.Platform.MigrationOrderTest.Documents do
    use Ash.Domain, validate_config_inclusion?: false

    resources do
      resource Lagrange.Platform.MigrationOrderTest.Bom
      resource Lagrange.Platform.MigrationOrderTest.BomLine
    end
  end
  """

  # As the generator leaves a document whose versions point back at it.
  @main """
  defmodule Lagrange.Platform.MigrationOrderTest.AddOrders do
    use Ecto.Migration

    def up do
      create table(:order_versions, primary_key: false) do
        add :id, :uuid, null: false, primary_key: true
        add :tenant_id, :uuid, null: false
        add :source_id, :uuid
      end

      create table(:order_orders, primary_key: false) do
        add :id, :uuid, null: false, primary_key: true
      end

      alter table(:order_versions) do
        modify :source_id,
               references(:order_orders,
                 column: :id,
                 with: [tenant_id: :tenant_id],
                 name: "order_versions_source_id_fkey",
                 type: :uuid
               )
      end

      # The tenant of an order.
      alter table(:order_orders) do
        add :note, :text
        add :tenant_id, :uuid, null: false
      end

      execute(\"\"\"
      ALTER TABLE order_orders ENABLE ROW LEVEL SECURITY
      \"\"\")
    end

    def down do
      execute(\"\"\"
      ALTER TABLE order_orders DISABLE ROW LEVEL SECURITY
      \"\"\")

      alter table(:order_orders) do
        remove :tenant_id
        remove :note
      end

      drop constraint(:order_versions, "order_versions_source_id_fkey")

      alter table(:order_versions) do
        modify :source_id, :uuid
      end

      drop table(:order_orders)

      drop table(:order_versions)
    end
  end
  """

  defp keys(table, columns) do
    """
    defmodule Lagrange.Platform.MigrationOrderTest.AddOrders1 do
      use Ecto.Migration

      @disable_ddl_transaction true
      @disable_migration_lock true

      def up do
        create index(:#{table}, #{inspect(columns)},
                 name: "#{table}_key",
                 unique: true,
                 concurrently: true
               )
      end

      def down do
        drop_if_exists index(:#{table}, #{inspect(columns)}, name: "#{table}_key")
      end
    end
    """
  end

  defp write(dir, files) do
    for {name, source} <- files do
      path = Path.join(dir, name)
      File.write!(path, source)
      path
    end
  end

  defp sources(dir),
    do: for(path <- Enum.sort(Path.wildcard(dir <> "/*.exs")), do: {path, File.read!(path)})

  defp names(dir), do: for({path, _} <- sources(dir), do: Path.basename(path))

  # Runs every migration up, then down, in the test's own transaction.
  defp up_and_down(dir) do
    modules =
      for {path, _source} <- sources(dir) do
        {[{module, _}], _diagnostics} = Code.with_diagnostics(fn -> Code.compile_file(path) end)
        module
      end

    for {direction, order} <- [up: modules, down: Enum.reverse(modules)], module <- order do
      Ecto.Migration.Runner.run(
        TestRepo,
        TestRepo.config(),
        1,
        module,
        :forward,
        direction,
        direction,
        log: false
      )
    end
  end

  @tag subject: "platform/FR-330/a-new-tenant-document-migrates"
  test "a new document's migrations run from an empty database", %{tmp_dir: dir} do
    Code.with_diagnostics(fn -> Code.compile_string(@documents) end)
    LagrangeTestKit.Shell.capture()

    layer = %{
      app: :order_shop,
      source: dir,
      domains: [Lagrange.Platform.MigrationOrderTest.Documents],
      check?: false
    }

    Codegen.run_layers([layer], ["add_boms"], &Mix.Task.get!("ash.codegen").run/1)

    migrations = Path.join(dir, "priv/repo/migrations")
    documents = for {path, source} <- sources(migrations), source =~ "order_boms", do: path

    assert [_one] = documents
    assert MigrationOrder.faults(sources(migrations)) == []

    only = Path.join(dir, "only")
    File.mkdir_p!(only)
    for path <- documents, do: File.cp!(path, Path.join(only, Path.basename(path)))
    up_and_down(only)
  end

  @tag subject: "platform/FR-330/columns-keys-foreign-keys"
  test "a late tenant column and key come before the foreign key", %{tmp_dir: dir} do
    paths =
      write(dir, [
        {"20261224000000_add_orders.exs", @main},
        {"20261224000001_add_orders_1.exs", keys("order_orders", [:tenant_id, :id])}
      ])

    assert [{_path, fault}] = MigrationOrder.faults(sources(dir))
    assert fault =~ "order_versions_source_id_fkey"

    MigrationOrder.fix(paths)

    assert names(dir) == ["20261224000000_add_orders.exs"]
    assert MigrationOrder.faults(sources(dir)) == []
    up_and_down(dir)
  end

  @tag subject: "platform/FR-330/a-key-of-an-existing-table"
  test "a key of a table that was there before is built first, concurrently", %{tmp_dir: dir} do
    main = """
    defmodule Lagrange.Platform.MigrationOrderTest.AddOrders do
      use Ecto.Migration

      def up do
        create table(:order_lines, primary_key: false) do
          add :id, :uuid, null: false, primary_key: true
          add :tenant_id, :uuid, null: false

          add :order_id,
              references(:order_orders, column: :id, with: [tenant_id: :tenant_id], type: :uuid)
        end
      end

      def down do
        drop table(:order_lines)
      end
    end
    """

    paths =
      write(dir, [
        {"20261224000000_add_lines.exs", main},
        {"20261224000001_add_lines_1.exs", keys("order_orders", [:tenant_id, :id])}
      ])

    assert [_fault] = MigrationOrder.faults(sources(dir))
    MigrationOrder.fix(paths)

    assert names(dir) == ["20261224000000_add_lines_1.exs", "20261224000001_add_lines.exs"]
    assert MigrationOrder.faults(sources(dir)) == []
    assert dir |> sources() |> hd() |> elem(1) =~ "concurrently: true"
  end

  @tag subject: "deployment/FR-235/a-foreign-key-before-its-key"
  test "the check names a late key and an index created twice", %{tmp_dir: dir} do
    twice =
      String.replace(
        @main,
        "    execute(\"\"\"\n    ALTER TABLE order_orders ENABLE",
        "    create unique_index(:order_orders, [:tenant_id, :id], name: \"order_orders_key\")\n\n" <>
          "    execute(\"\"\"\n    ALTER TABLE order_orders ENABLE"
      )

    paths =
      write(dir, [
        {"20261224000000_add_orders.exs", twice},
        {"20261224000001_add_orders_1.exs", keys("order_orders", [:tenant_id, :id])}
      ])

    error =
      assert_raise Mix.Error, fn -> Mix.Tasks.Lagrange.Migrations.Check.run(paths) end

    assert error.message =~
             "20261224000000_add_orders.exs: foreign key `order_versions_source_id_fkey` comes before"

    assert error.message =~
             "20261224000001_add_orders_1.exs: index `order_orders_key` is created a second time"
  end
end
