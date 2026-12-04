defmodule Gatehouse.OpenSpec.ChangePathRefsTest do
  @moduledoc "A test that loads a change's path dies on archive (`verification/FR-1428`)."
  # guards: Gatehouse.OpenSpec.ChangePathRefs
  use ExUnit.Case, async: true

  alias Gatehouse.OpenSpec.{ArchiveReady, ChangePathRefs}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @loader ~s|Code.require_file("../../openspec/| <>
            ~s|changes/a/contract/support/x.exs", __DIR__)|

  defp write(dir, path, body) do
    File.mkdir_p!(Path.dirname(Path.join(dir, path)))
    File.write!(Path.join(dir, path), body)
  end

  setup %{tmp_dir: dir} do
    write(dir, ".gatehouse.exs", "[]\n")
    write(dir, "openspec/changes/a/.openspec.yaml", "status: approved\n")
    write(dir, "openspec/changes/a/tasks.md", "- [x] 1.1 done\n")
    write(dir, "test/x/loader_test.exs", "defmodule L do\n  #{@loader}\nend\n")

    write(
      dir,
      "test/x/fixture_test.exs",
      ~S|File.write!(Path.join(root, "openspec/changes/a/x"), "")|
    )

    :ok
  end

  @tag scenario: "verification/FR-1428/S1"
  test "archive_ready names the file and line that load the change's path", %{tmp_dir: dir} do
    assert [%{file: "test/x/loader_test.exs", line: 2, change: "a"}] = ChangePathRefs.refs(dir)

    assert Enum.any?(
             ArchiveReady.reasons(dir, "a"),
             &(&1 =~ "test/x/loader_test.exs:2" and &1 =~ "test/support")
           )
  end

  @tag scenario: "verification/FR-1428/S2"
  test "the check reports a reference to a change that is archived or missing", %{tmp_dir: dir} do
    assert ChangePathRefs.findings(dir) == []

    File.rename!(Path.join(dir, "openspec/changes/a"), Path.join(dir, "openspec/changes/gone"))

    assert [%{file: "test/x/loader_test.exs", line: 2, message: message}] =
             ChangePathRefs.findings(dir)

    assert message =~ "test/support"
  end
end
