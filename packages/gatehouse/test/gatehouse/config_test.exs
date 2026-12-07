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

  test "a read of one key leaves out a newer file's unknown keys and other sections", %{
    tmp_dir: dir
  } do
    write(
      dir,
      "[extensions: [#{inspect(Extension)}], vm_schedulers: :off, metric: 1, extra: [nope: 1]]"
    )

    log =
      ExUnit.CaptureLog.capture_log(fn ->
        assert Config.get(:vm_schedulers, :share, dir) == :off
        assert Config.section(:docs, dir) == []
      end)

    assert log =~ "unknown keys [:metric]"
    assert_raise ArgumentError, ~r/:metric/, fn -> Config.read(dir) end
    assert_raise ArgumentError, ~r/:nope/, fn -> Config.section(:extra, dir) end
  end

  @tag scenario: "testing/FR-1284/S3"
  test "vm_schedulers is a known key", %{tmp_dir: dir} do
    write(dir, "[vm_schedulers: :off]")
    assert Config.get(:vm_schedulers, :share, dir) == :off
  end

  test "an extension's key is validated by the extension", %{tmp_dir: dir} do
    write(dir, "[extensions: [#{inspect(Extension)}], extra: [path: \"x\"]]")

    assert Config.section(:extra, dir) == [depth: 1, path: "x"] or
             Config.section(:extra, dir) == [path: "x", depth: 1]

    write(dir, "[extensions: [#{inspect(Extension)}], extra: [nope: 1]]")
    assert_raise ArgumentError, ~r/:nope/, fn -> Config.read(dir) end
  end

  test "a section of an extension this project does not load passes through unvalidated", %{
    tmp_dir: dir
  } do
    write(
      dir,
      "[extensions: [#{inspect(Extension)}, Not.Loaded.Here], extra: [path: \"x\"], other: [any: 1]]"
    )

    assert Config.section(:other, dir) == [any: 1]

    assert_raise ArgumentError, ~r/:nope/, fn ->
      write(dir, "[extensions: [#{inspect(Extension)}, Not.Loaded.Here], extra: [nope: 1]]")
      Config.read(dir)
    end
  end
end
