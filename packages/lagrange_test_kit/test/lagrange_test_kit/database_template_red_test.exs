defmodule LagrangeTestKit.DatabaseTemplateRedTest do
  # protects: coding-loop/FR-10242 a template build that fails raises one line naming
  # the migration and its error, as a red of the tree, never of the seat; and
  # testing/FR-12200 one that lost its database is a red of the seat.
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

  @lost ~s|{:error, %DBConnection.ConnectionError{message: "timed out after 15000ms"}}|

  @tag scenario: "testing/FR-12200/S1"
  test "a build that lost its connection raises the connection's error", %{tmp_dir: dir} do
    for script <- [
          ~s|raise MatchError, term: "#{String.replace(@lost, "\"", "'")}"|,
          ~s|raise "DBConnection.ConnectionError tcp recv: closed"|
        ] do
      build = Database.mix_build(dir, ["run", "--no-mix-exs", "-e", script])

      capture_io(fn ->
        error =
          assert_raise DBConnection.ConnectionError, fn ->
            build.("ecto://u:p@localhost:5432/tpl")
          end

        assert error.message =~ "the test template build lost its database: ** ("
        assert error.message =~ "the seat is red, not the tree"
        refute error.message =~ "the test template does not build"
      end)
    end
  end

  @tag scenario: "testing/FR-12200/S2"
  test "a refusal of the server beside a lost connection stays the tree's", %{tmp_dir: dir} do
    script =
      ~s|IO.puts("** (Postgrex.Error) ERROR 42830"); raise "DBConnection.ConnectionError closed"|

    build = Database.mix_build(dir, ["run", "--no-mix-exs", "-e", script])

    capture_io(fn ->
      error = assert_raise RuntimeError, fn -> build.("ecto://u:p@localhost:5432/tpl") end
      assert error.message =~ "the test template does not build: ** (Postgrex.Error) ERROR 42830"
    end)
  end
end
