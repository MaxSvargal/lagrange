# protects: a loop host test's copy of its module's template is its own tree: a later write to the template does not reach it (design D4.2 of cut-the-cost-of-the-slowest-tests)
defmodule LagrangeHost.LoopHostCaseTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  test "a copy does not see a later write to the template, in place or new", %{tmp_dir: dir} do
    template = Path.join(dir, "template")
    work = Path.join(dir, "work")
    File.mkdir_p!(Path.join(template, "sub"))
    File.write!(Path.join(template, "sub/file"), "before\n")
    File.chmod!(Path.join(template, "sub/file"), 0o750)

    assert %{tmp_dir: ^work} =
             LagrangeHost.LoopHostCase.copy(%{loop_template: template, loop_work: work})

    {:ok, fd} = :file.open(Path.join(template, "sub/file"), [:read, :write, :binary])
    :ok = :file.pwrite(fd, 0, "AFTER!")
    :ok = :file.close(fd)
    File.write!(Path.join(template, "sub/new"), "new\n")

    assert File.read!(Path.join(work, "sub/file")) == "before\n"
    refute File.exists?(Path.join(work, "sub/new"))

    assert File.stat!(Path.join(work, "sub/file")).mode ==
             File.stat!(Path.join(template, "sub/file")).mode
  end
end
