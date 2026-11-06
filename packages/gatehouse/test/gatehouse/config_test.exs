defmodule Gatehouse.ConfigTest do
  use ExUnit.Case, async: true

  alias Gatehouse.Config

  defmodule Extension do
    @behaviour Gatehouse.Config.Section
    def key, do: :extra
    def validate(section), do: Keyword.validate!(section, [:path, depth: 1])
  end

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp write(dir, text), do: File.write!(Path.join(dir, ".gatehouse.exs"), text)

  test "reads the project's keyword list", %{tmp_dir: dir} do
    write(dir, ~s([table: "docs/gates.md", tests: [store: "passes"]]))
    assert Config.read(dir) == [table: "docs/gates.md", tests: [store: "passes"]]
    assert Config.get(:table, nil, dir) == "docs/gates.md"
    assert Config.section(:tests, dir) == [store: "passes"]
    assert Config.section(:docs, dir) == []
  end

  test "an absent file is an empty config", %{tmp_dir: dir} do
    assert Config.read(dir) == []
  end

  test "an unknown key fails with the known ones listed", %{tmp_dir: dir} do
    write(dir, "[tabel: 1]")
    error = assert_raise ArgumentError, fn -> Config.read(dir) end
    assert error.message =~ ":tabel"
    assert error.message =~ ":table"
  end

  test "an extension's key is validated by the extension", %{tmp_dir: dir} do
    write(dir, "[extensions: [#{inspect(Extension)}], extra: [path: \"x\"]]")

    assert Config.section(:extra, dir) == [depth: 1, path: "x"] or
             Config.section(:extra, dir) == [path: "x", depth: 1]

    write(dir, "[extensions: [#{inspect(Extension)}], extra: [nope: 1]]")
    assert_raise ArgumentError, ~r/:nope/, fn -> Config.read(dir) end
  end
end
