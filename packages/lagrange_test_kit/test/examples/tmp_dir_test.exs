defmodule KitTest.Examples.TmpDirTest do
  use KitTest.Case, async: true

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  test "a tagged test gets its own directory", %{tmp_dir: dir} do
    File.write!(Path.join(dir, "note.txt"), "hello")
    assert File.ls!(dir) == ["note.txt"]
  end
end
