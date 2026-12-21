defmodule Gatehouse.MigrationsTest do
  # protects: coding-loop/FR-10242 a landing whose diff touches a migration or a
  # resource snapshot builds the migration chain on an empty database, and a red
  # refuses it naming the migration.
  use ExUnit.Case, async: true

  alias Gatehouse.{Config, Landing, Migrations, StaticCheck, Steps}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @migration "priv/repo/migrations/20261220233805_add_kit_recipes.exs"
  @red """
  ==> building the test template lagrange_tpl_0123456789abcdef
  ** (Postgrex.Error) ERROR 42830 (invalid_foreign_key) there is no unique constraint matching given keys for referenced table "items"
      #{@migration}:14: Resher.Repo.Migrations.AddKitRecipes.up/0
  """

  defp stub(dir, out, status) do
    path = Path.join(dir, "mix")
    File.write!(Path.join(dir, "out.txt"), out)

    File.write!(
      path,
      "#!/bin/sh\necho \"$@\" >> #{dir}/ran.txt\ncat #{dir}/out.txt\nexit #{status}\n"
    )

    File.chmod!(path, 0o755)
    path
  end

  defp ran(dir), do: File.read(Path.join(dir, "ran.txt"))

  test "the step runs on a migration or a resource snapshot and is a landing's static step" do
    step = Steps.step(:migrations)
    regex = Gatehouse.Glob.to_regex(step.paths)

    for path <- [@migration, "packages/p/priv/repo/tenant_migrations/20261220000000_a.exs"],
        do: assert(path =~ regex)

    assert "priv/resource_snapshots/repo/kit_recipes/20261220233805.json" =~ regex
    refute "lib/resher/kits.ex" =~ regex
    assert StaticCheck.steps(["text", "migrations", "compile"]) == ["compile", "migrations"]
  end

  test "a diff with no migration or snapshot builds nothing", %{tmp_dir: dir} do
    mix = stub(dir, @red, 1)
    assert :ok = Config.with_scoped(:mix, mix, fn -> Migrations.run(dir, ["lib/a.ex"]) end)
    assert {:error, :enoent} = ran(dir)
  end

  test "a broken migration refuses the landing naming the migration", %{tmp_dir: dir} do
    mix = stub(dir, @red, 1)

    assert {:error, message} =
             Config.with_scoped(:mix, mix, fn -> Migrations.run(dir, [@migration]) end)

    assert message =~
             "the migration chain of . does not build on a scratch database at #{@migration}"

    assert message =~ "42830"
    assert {:ok, "test --exclude test\n"} = ran(dir)
    assert Enum.any?(Landing.findings("static", message), &(&1.file == @migration))
  end

  test "a chain that builds passes", %{tmp_dir: dir} do
    mix = stub(dir, "", 0)
    assert :ok = Config.with_scoped(:mix, mix, fn -> Migrations.run(dir, [@migration]) end)
  end
end
