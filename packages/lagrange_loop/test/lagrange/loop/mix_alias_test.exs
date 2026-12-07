unless Code.ensure_loaded?(Lagrange.Loop.MixAlias),
  do: Code.require_file("../../../priv/mix/loop_alias.exs", __DIR__)

defmodule Lagrange.Loop.MixAliasTest do
  # protects: coding-loop/FR-509 a read-only loop command on a current build
  # takes no build lock: the alias knows the read-only commands and finds a
  # path dependency stale only when a source is not older than its manifest.
  use ExUnit.Case, async: true

  alias Lagrange.Loop.MixAlias

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  test "the read-only commands are the reading ones" do
    for args <- [["status"], ["status", "--json"], ["inbox"], ["log", "ab12"], ["sessions"]],
        do: assert(MixAlias.read_only?(args), inspect(args))

    for args <- [["run", "c"], ["watch"], ["sessions", "add", "x"], ["stop"], []],
        do: refute(MixAlias.read_only?(args), inspect(args))
  end

  test "a path dependency is stale with no manifest or a source not older than it", %{
    tmp_dir: dir
  } do
    dep = Path.join(dir, "dep")
    build = Path.join(dir, "_build")
    manifest = Path.join([build, "lib", "dep", ".mix", "compile.elixir"])
    File.mkdir_p!(Path.join(dep, "lib"))
    File.write!(Path.join(dep, "lib/a.ex"), "a")
    File.write!(Path.join(dep, "mix.exs"), "m")

    assert MixAlias.stale([dep: dep], build) == [:dep]

    old = System.os_time(:second) - 100

    for path <- [
          dep,
          Path.join(dep, "lib"),
          Path.join(dep, "lib/a.ex"),
          Path.join(dep, "mix.exs")
        ],
        do: File.touch!(path, old)

    File.mkdir_p!(Path.dirname(manifest))
    File.write!(manifest, "")
    File.touch!(manifest, old + 10)
    assert MixAlias.stale([dep: dep], build) == []

    File.touch!(Path.join(dep, "lib/a.ex"), old + 10)
    assert MixAlias.stale([dep: dep], build) == [:dep]
  end
end
