defmodule LagrangeHost.ToolsCacheTest do
  # protects: a converge of a fresh tree asks Galaxy for nothing it already gave (testing/FR-1599).
  use ExUnit.Case, async: true

  alias LagrangeHost.Tools

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: tmp} do
    counter = :counters.new(1, [])

    install = fn args ->
      :counters.add(counter, 1, 1)
      dir = Enum.at(args, Enum.find_index(args, &(&1 == "-p")) + 1)
      File.mkdir_p!(Path.join(dir, "ansible_collections/a"))
      0
    end

    ensure = fn dir ->
      Tools.ensure_dir(%{pin: "ops/none"}, tmp, dir,
        install: install,
        cache: Path.join(tmp, "cache")
      )
    end

    {:ok, ensure: ensure, installs: fn -> :counters.get(counter, 1) end}
  end

  defp tree(tmp, name, requirements) do
    dir = Path.join(tmp, name)
    File.mkdir_p!(dir)
    File.write!(Path.join(dir, "requirements.yml"), requirements)
    dir
  end

  defp collections(dir) do
    {:ok, entry} = File.read_link(Path.join(dir, ".collections"))
    assert File.dir?(Path.join(entry, "ansible_collections/a"))
    entry
  end

  @tag scenario: "testing/FR-1599/S1"
  test "a fresh tree links to the kept collections and installs nothing", ctx do
    one = tree(ctx.tmp_dir, "one", "collections: [{name: a.b}]\n")
    two = tree(ctx.tmp_dir, "two", "collections: [{name: a.b}]\n")

    assert ctx.ensure.(one) == :installed
    assert ctx.ensure.(two) == :current
    assert ctx.installs.() == 1
    assert collections(one) == collections(two)
    assert File.ls!(Path.join(ctx.tmp_dir, "cache")) == [Path.basename(collections(one))]
  end

  @tag scenario: "testing/FR-1599/S2"
  test "a changed requirements file installs once for every tree", ctx do
    one = tree(ctx.tmp_dir, "one", "collections: [{name: a.b}]\n")
    assert ctx.ensure.(one) == :installed
    old = collections(one)

    more = "collections: [{name: a.b}, {name: a.c}]\n"
    one = tree(ctx.tmp_dir, "one", more)
    two = tree(ctx.tmp_dir, "two", more)

    assert ctx.ensure.(one) == :installed
    assert ctx.ensure.(two) == :current
    assert ctx.installs.() == 2
    assert collections(one) == collections(two)
    assert collections(one) != old
    assert File.dir?(old)
  end
end
