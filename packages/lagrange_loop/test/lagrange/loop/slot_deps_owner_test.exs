# protects: coding-loop/FR-10190 the slot prepare replaces each deps file another account owns with its own copy, contents, mode and times kept
defmodule Lagrange.Loop.SlotDepsOwnerTest do
  @moduledoc """
  On 178 on 2026-12-18 RESHER slots held 14060 `deps/` files of dev1bel and
  dev3bel, and the runner's compile failed: "could not compile dependency
  :phoenix ... File.CopyError ... not owner".
  """
  use ExUnit.Case, async: true

  alias Lagrange.Loop.Slot

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @tag scenario: "coding-loop/FR-10190/S1"
  # With uid 0 every file of this account stands for one another account owns.
  test "each deps file another account owns becomes this account's copy", %{tmp_dir: dir} do
    file = Path.join(dir, "deps/phoenix/priv/templates/core_components.ex.eex")
    build = Path.join(dir, "_build/test/lib/phoenix/ebin/a.beam")

    for f <- [file, build] do
      File.mkdir_p!(Path.dirname(f))
      File.write!(f, "eex")
    end

    File.chmod!(file, 0o640)
    File.touch!(file, 1_700_000_000)
    before = for f <- [file, build], into: %{}, do: {f, File.stat!(f, time: :posix)}

    assert Slot.own_deps(dir, "0") == []

    now = File.stat!(file, time: :posix)
    assert now.inode != before[file].inode
    assert {now.mtime, now.mode, File.read!(file)} == {1_700_000_000, before[file].mode, "eex"}
    assert File.stat!(build).inode == before[build].inode
    assert File.ls!(Path.dirname(file)) == ["core_components.ex.eex"]
  end

  @tag scenario: "coding-loop/FR-10190/S1"
  test "files this account owns and a slot with no deps are left", %{tmp_dir: dir} do
    file = Path.join(dir, "deps/a/x")
    File.mkdir_p!(Path.dirname(file))
    File.write!(file, "x")
    inode = File.stat!(file).inode
    {uid, 0} = System.cmd("id", ["-u"])

    assert Slot.own_deps(dir, String.trim(uid)) == []
    assert File.stat!(file).inode == inode
    assert Slot.own_deps(Path.join(dir, "none"), "0") == []
  end
end
