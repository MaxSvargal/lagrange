defmodule Gatehouse.StaticCheckTest do
  use ExUnit.Case, async: true

  alias Gatehouse.{Config, GitFixture, StaticCheck, Steps}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @never_compiled "property(for x <- items, do: %{}, x)\n"

  setup %{tmp_dir: dir} do
    GitFixture.repo!(dir, %{
      "lib/a.ex" => "defmodule A do\nend\n",
      "test/fixtures/never_compiled.exs" => @never_compiled,
      "notes.txt" => "f(\n"
    })

    {:ok, dir: dir}
  end

  @tag scenario: "gates/FR-1993/S1"
  test "a tracked fixture no compile reaches is named when it does not parse", %{dir: dir} do
    assert [{"test/fixtures/never_compiled.exs", why}] = StaticCheck.unparsed(dir)
    assert why =~ "line 1"
  end

  @tag scenario: "gates/FR-1993/S2"
  test "the precommit format step refuses an unparseable tracked file", %{dir: dir} do
    error =
      assert_raise Mix.Error, fn ->
        Config.with_scoped(:root, dir, fn -> Steps.step(:format).run.([]) end)
      end

    assert error.message =~ "test/fixtures/never_compiled.exs"
  end

  test "an untracked file is not judged", %{dir: dir} do
    File.write!(Path.join(dir, "lib/draft.ex"), "defmodule Draft do\n")
    assert [{"test/fixtures/never_compiled.exs", _}] = StaticCheck.unparsed(dir)
  end
end
