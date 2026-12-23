defmodule Ops.Gates.SourceRules.TempNamesTest do
  # guards: gates/FR-1580 two processes or accounts of one host that take
  # the same temporary file, so one gate dies on the other's file.
  use ExUnit.Case, async: true

  alias Gatehouse.SourceRules

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp findings(dir, body) do
    path = Path.join(dir, "packages/a/lib/a.ex")
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, "defmodule A do\n  def path, do: #{body}\nend\n")

    SourceRules.findings([Ops.Gates.SourceRules.TempNames], dir, "temp_names", config_root: dir)
  end

  test "a name made unique by System.unique_integer alone or with the pid is named", %{
    tmp_dir: dir
  } do
    for name <- ["a-", "a-\#{System.pid()}-"] do
      body = ~s|Path.join(System.tmp_dir!(), "#{name}\#{System.unique_integer([:positive])}")|
      assert [%{file: "packages/a/lib/a.ex", line: 2, message: message}] = findings(dir, body)
      assert message =~ "Gatehouse.TempPath"
    end
  end

  test "the helper, a random part and a unique integer elsewhere pass", %{tmp_dir: dir} do
    for body <- [
          ~s|Gatehouse.TempPath.path("a")|,
          ~S|Path.join(System.tmp_dir!(), "a-#{System.pid()}-#{:rand.uniform(9)}")|,
          ~S|{System.tmp_dir!(), "id-#{System.unique_integer()}"}|
        ],
        do: assert(findings(dir, body) == [])
  end
end
