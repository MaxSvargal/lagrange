defmodule LagrangeTestKit.DatabaseTemplateRedTest do
  # protects: coding-loop/FR-10242 a template build that fails raises one line naming
  # the migration and its error, as a red of the tree, never of the seat.
  use ExUnit.Case, async: true

  import ExUnit.CaptureIO

  alias LagrangeTestKit.Database

  @moduletag tmp_dir: true

  @migration "priv/repo/migrations/20261220233805_add_kit_recipes.exs"

  test "the line names the migration and the first error" do
    output = """
    ==> building the test template lagrange_tpl_0123456789abcdef
    ** (Postgrex.Error) ERROR 42830 (invalid_foreign_key) there is no unique constraint
        #{@migration}:14: Resher.Repo.Migrations.AddKitRecipes.up/0
    """

    assert Database.template_red(output) ==
             "the test template does not build at #{@migration}: ** (Postgrex.Error) ERROR " <>
               "42830 (invalid_foreign_key) there is no unique constraint; the tree is red, " <>
               "not the seat: fix the migration"
  end

  test "a mix build that fails raises that line", %{tmp_dir: dir} do
    script = ~s|IO.puts("#{@migration}:14"); raise "ERROR 42830"|
    build = Database.mix_build(dir, ["run", "--no-mix-exs", "-e", script])

    capture_io(fn ->
      error = assert_raise RuntimeError, fn -> build.("ecto://u:p@localhost:5432/tpl") end
      assert error.message =~ "the test template does not build at #{@migration}"
      assert error.message =~ "ERROR 42830"
    end)
  end
end
