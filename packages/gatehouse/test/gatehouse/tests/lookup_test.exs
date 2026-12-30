defmodule Gatehouse.Tests.LookupTest do
  # protects: testing/FR-001, a path answered wrongly leaves a test unselected
  use ExUnit.Case, async: true

  alias Gatehouse.Tests.Lookup

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    for path <- ["lib/a.ex", "lib/b.ex", "priv/built.txt", "app/config/deep/c.exs"] do
      File.mkdir_p!(Path.join(dir, Path.dirname(path)))
      File.write!(Path.join(dir, path), "")
    end

    File.mkdir_p!(Path.join(dir, "empty.d"))
    {:ok, lookup: Lookup.new(dir, ["lib/a.ex", "lib/b.ex", "app/config/deep/c.exs"])}
  end

  test "a glob answers its listed files, and nil only where no file is", ctx do
    for {glob, files} <- [
          {"lib/*.ex", ["lib/a.ex", "lib/b.ex"]},
          {"app/**", ["app/config/deep/c.exs"]},
          {"priv/*", []},
          {"*.d", nil},
          {"none/*", nil}
        ] do
      assert {glob, Lookup.glob(ctx.lookup, Path.join(ctx.tmp_dir, glob))} == {glob, files}
    end
  end

  test "a path is a file or a directory as the file system has it", ctx do
    for path <- ["lib/a.ex", "lib", "priv/built.txt", "none", "none/deep/a.ex", "lib/a.ex/b"] do
      full = Path.join(ctx.tmp_dir, path)
      assert {path, Lookup.regular?(ctx.lookup, full)} == {path, File.regular?(full)}
      assert {path, Lookup.dir?(ctx.lookup, full)} == {path, File.dir?(full)}
    end
  end

  test "each path and glob is asked of the file system once", ctx do
    file = Path.join(ctx.tmp_dir, "lib/a.ex")
    glob = Path.join(ctx.tmp_dir, "lib/*.ex")
    asked = fn -> {Lookup.regular?(ctx.lookup, file), Lookup.glob(ctx.lookup, glob)} end

    first = asked.()
    File.rm_rf!(Path.join(ctx.tmp_dir, "lib"))
    assert asked.() == first
    assert first == {true, ["lib/a.ex", "lib/b.ex"]}
  end

  test "a guard names the nearest place that is there", ctx do
    from = &Lookup.guarded(ctx.lookup, &1, Path.join(ctx.tmp_dir, "app/config/deep"))
    assert from.("config/deep") == ["app/config/deep/c.exs"]
    assert from.("lib/a.ex") == ["lib/a.ex"]
    assert from.("priv/built.txt") == []
    assert from.("none/there") == []
  end
end
