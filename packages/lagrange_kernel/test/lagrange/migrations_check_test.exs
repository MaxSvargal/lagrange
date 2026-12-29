defmodule Mix.Tasks.Lagrange.Migrations.CheckTest do
  @moduledoc """
  `mix lagrange.migrations.check` on a fixture project in its own git
  repository: a new destructive migration without the contraction mark fails
  naming it, the marked one with its move passes, and a migration the base
  already holds is not read. `findings/1` is checked on generated bodies.
  """
  # protects: deployment/FR-235, deployment/FR-072
  # Sync: node_cwd -- each case runs the task in a fixture project, which changes the working directory and the Mix project.
  use ExUnit.Case, async: false
  use ExUnitProperties

  alias Mix.Tasks.Lagrange.Migrations.Check

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup do
    Gatehouse.Config.put_scoped(:base_env, :unset)
  end

  @drop_notes """
  defmodule Shop.Repo.Migrations.DropNotes do
    use Ecto.Migration

    def change do
      alter table(:orders) do
        remove :notes
      end
    end
  end
  """

  @add_total """
  defmodule Shop.Repo.Migrations.AddTotal do
    use Ecto.Migration

    def change do
      alter table(:orders) do
        add :total, :decimal
      end
    end
  end
  """

  @tag scenario: "deployment/FR-072/S4"
  @tag subject: "deployment/FR-072/S4/an-extension-created-if-absent-passes-the-check"
  test "an execute creating an extension if it is absent is additive and passes", %{tmp_dir: dir} do
    shop(dir, %{}, %{"20261101000001_add_vector.exs" => extension_migration("IF NOT EXISTS ")})

    in_shop(dir, [])
  end

  @tag scenario: "deployment/FR-072/S5"
  @tag subject: "deployment/FR-072/S5/an-extension-created-without-the-guard-is-refused"
  test "an execute creating an extension without IF NOT EXISTS is still refused", %{tmp_dir: dir} do
    shop(dir, %{}, %{"20261101000001_add_vector.exs" => extension_migration("")})

    error = assert_raise Mix.Error, fn -> in_shop(dir, []) end
    assert error.message =~ "unclassifiable: `execute"
  end

  @tag scenario: "deployment/FR-235/S1"
  @tag subject: "deployment/FR-235/S1/a-product-s-unmarked-drop"
  test "a new unmarked drop fails naming the migration and the operation", %{tmp_dir: dir} do
    shop(dir, %{}, %{"20261101000000_drop_notes.exs" => @drop_notes})

    error = assert_raise Mix.Error, fn -> in_shop(dir, []) end

    assert error.message =~
             "priv/repo/migrations/20261101000000_drop_notes.exs: drop: `remove :notes`"
  end

  @tag scenario: "deployment/FR-235/S2"
  @tag subject: "deployment/FR-235/S2/a-marked-contraction-with-its-move"
  test "the same drop marked as a contraction and naming its move passes", %{tmp_dir: dir} do
    guarded =
      String.replace(@drop_notes, "  def change do\n", """
        Module.register_attribute(__MODULE__, :contraction, persist: true)
        Module.register_attribute(__MODULE__, :moves, persist: true)
        @contraction true
        @moves [Shop.Moves.CopyNotes]

        def change do
          if repo().exists?(unmoved()), do: raise("move the notes first")
      """)

    shop(dir, %{}, %{"20261101000000_drop_notes.exs" => guarded})

    assert in_shop(dir, []) == :ok
  end

  @tag subject: "Mix.Tasks.Lagrange.Migrations.Check.unregistered/1"
  test "a marker nothing reads must be registered, or a fresh database fails the suite" do
    set = "  @contraction true\n  @moves [Shop.Moves.CopyNotes]\n"
    migration = "defmodule Shop.M do\n  use Ecto.Migration\n#{set}  def change, do: :ok\nend\n"

    assert Check.unregistered(migration) == [
             "@contraction is set and never read: add " <>
               "`Module.register_attribute(__MODULE__, :contraction, persist: true)` before it",
             "@moves is set and never read: add " <>
               "`Module.register_attribute(__MODULE__, :moves, persist: true)` before it"
           ]

    registered =
      String.replace(
        migration,
        set,
        "  Module.register_attribute(__MODULE__, :contraction, persist: true)\n" <>
          "  Module.register_attribute(__MODULE__, :moves, persist: true)\n" <> set
      )

    assert Check.unregistered(registered) == []

    assert Check.unregistered(
             String.replace(migration, "def change, do: :ok", "def change, do: @moves")
           ) ==
             [hd(Check.unregistered(migration))]

    assert Check.unregistered(@add_total) == []
  end

  @tag scenario: "deployment/FR-235/S3"
  @tag subject: "deployment/FR-235/S3/an-old-migration-is-not-read"
  test "a drop the base already holds is not read", %{tmp_dir: dir} do
    shop(
      dir,
      %{"20261001000000_drop_notes.exs" => @drop_notes},
      %{"20261101000000_add_total.exs" => @add_total}
    )

    assert in_shop(dir, []) == :ok
  end

  @tag scenario: "testing/FR-1556/S5"
  @tag subject: "testing/FR-1556/S5/a-stale-local-main"
  test "a migration landed on origin/main past a stale local main is not read", %{tmp_dir: dir} do
    shop(dir, %{}, %{"20261001000000_drop_notes.exs" => @drop_notes})
    git(dir, ["update-ref", "refs/remotes/origin/main", "HEAD"])

    said = ExUnit.CaptureIO.capture_io(fn -> in_shop(dir, []) end)
    assert said =~ "lagrange.migrations.check: base origin/main (default)"
    assert said =~ "lagrange.migrations.check: 0 migration(s) checked"
  end

  @tag scenario: "deployment/FR-072/S1"
  @tag subject: "deployment/FR-072/S1/a-drop-without-the-contraction-mark"
  test "the failure names the operation, and the mark lets it through" do
    assert Check.findings(@drop_notes) == ["drop: `remove :notes`"]

    marked =
      String.replace(@drop_notes, "  def change do", "  @contraction true\n\n  def change do")

    assert Check.findings(marked) == []
  end

  @tag subject: "Mix.Tasks.Lagrange.Migrations.Check.findings/1"
  property "a contracting operation fails unmarked and passes marked; additive bodies pass" do
    check all(
            before <- StreamData.list_of(additive(), max_length: 2),
            operation <- contracting(),
            after_it <- StreamData.list_of(additive(), max_length: 2),
            # Thirty bodies cover each of the six contracting forms several times.
            max_runs: 30
          ) do
      body = Enum.join(before ++ [operation] ++ after_it, "\n")

      assert [_ | _] = Check.findings(migration(body, false))
      assert Check.findings(migration(body, true)) == []
      assert Check.findings(migration(Enum.join(before ++ after_it, "\n"), false)) == []
    end
  end

  @tag scenario: "deployment/FR-090/S3"
  @tag subject: "deployment/FR-090/S3/a-guarded-contraction-names-its-move"
  test "a guarded contraction fails until it names its move" do
    guard = "    if repo().exists?(unmoved()), do: raise(\"move first\")\n    drop table(:old)"

    unnamed = migration(guard, true)

    named =
      String.replace(unnamed, "@contraction true", "@contraction true\n  @moves [Some.Move]")

    assert Check.findings(unnamed) == ["guarded contraction names no move: add @moves [Module]"]
    assert Check.findings(named) == []
    assert Check.findings(migration("    drop table(:old)", true)) == []

    for not_a_module <- ["[:some_move]", "[{Some.Move, :run}]", ~s(["Some.Move"])] do
      unnamed_again =
        String.replace(
          unnamed,
          "@contraction true",
          "@contraction true\n  @moves #{not_a_module}"
        )

      assert Check.findings(unnamed_again) ==
               ["guarded contraction names no move: add @moves [Module]"]
    end
  end

  # A Mix project in `dir` whose `main` holds the `old` migrations and whose
  # checked-out branch adds the `new` ones in a commit.
  defp shop(dir, old, new) do
    File.write!(Path.join(dir, "mix.exs"), """
    defmodule Shop#{System.unique_integer([:positive])}.MixProject do
      use Mix.Project
      def project, do: [app: :shop, version: "0.1.0"]
    end
    """)

    File.write!(Path.join(dir, ".gatehouse.exs"), "[]\n")
    migrations = Path.join(dir, "priv/repo/migrations")
    File.mkdir_p!(migrations)
    git(dir, ["init", "--quiet", "--initial-branch=main"])
    write_all(migrations, old)
    commit(dir, "base")
    git(dir, ["checkout", "--quiet", "-b", "feature"])
    write_all(migrations, new)
    commit(dir, "feature")
  end

  defp write_all(dir, files),
    do: for({name, source} <- files, do: File.write!(Path.join(dir, name), source))

  defp commit(dir, message) do
    git(dir, ["add", "--all"])

    git(dir, [
      "-c",
      "user.name=fixture",
      "-c",
      "user.email=fixture@example.com",
      "commit",
      "--quiet",
      "--allow-empty",
      "-m",
      message
    ])
  end

  defp git(dir, args), do: {_, 0} = System.cmd("git", args, cd: dir, stderr_to_stdout: true)

  defp in_shop(dir, argv) do
    Mix.Project.in_project(:shop, dir, fn _module -> Check.run(argv) end)
  end

  defp extension_migration(guard) do
    """
    defmodule Shop.Repo.Migrations.AddVector do
      use Ecto.Migration

      def up, do: execute("CREATE EXTENSION #{guard}vector", "DROP EXTENSION vector")
      def down, do: execute("DROP EXTENSION vector")
    end
    """
  end

  defp migration(body, marked?) do
    """
    defmodule Shop.Repo.Migrations.Generated do
      use Ecto.Migration
    #{if marked?, do: "  @contraction true\n", else: ""}
      def up do
    #{body}
      end

      def down do
        drop table(:everything)
      end
    end
    """
  end

  defp name, do: StreamData.member_of(~w(users runs jobs notes))

  defp column, do: StreamData.member_of(~w(title body state owner_id))

  defp additive do
    StreamData.one_of([
      StreamData.map({name(), column()}, fn {t, c} ->
        "    alter table(:#{t}) do\n      add :#{c}_new, :text\n    end"
      end),
      StreamData.map(name(), fn t ->
        "    create table(:#{t}_new) do\n      add :title, :text\n    end\n    create index(:#{t}_new, [:title])"
      end),
      StreamData.map({name(), column()}, fn {t, c} ->
        "    create index(:#{t}, [:#{c}], concurrently: true)"
      end)
    ])
  end

  defp contracting do
    StreamData.one_of([
      StreamData.map({name(), column()}, fn {t, c} ->
        "    alter table(:#{t}) do\n      remove :#{c}\n    end"
      end),
      StreamData.map(name(), &"    drop table(:#{&1})"),
      StreamData.map({name(), column()}, fn {t, c} ->
        "    rename table(:#{t}), :#{c}, to: :#{c}_2"
      end),
      StreamData.map({name(), column()}, fn {t, c} ->
        "    alter table(:#{t}) do\n      modify :#{c}, :string, size: 10\n    end"
      end),
      StreamData.map({name(), column()}, fn {t, c} -> "    create index(:#{t}, [:#{c}])" end),
      StreamData.constant("    execute(\"ALTER TABLE users DROP COLUMN title\")")
    ])
  end
end
