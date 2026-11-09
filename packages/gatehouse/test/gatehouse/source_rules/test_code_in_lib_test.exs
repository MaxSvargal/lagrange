defmodule Gatehouse.SourceRules.TestCodeInLibTest do
  use ExUnit.Case, async: true

  alias Gatehouse.SourceRules

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @config ~s([source_rules: [lib: "packages/*/lib/**/*.ex"]])

  defp put(dir, rel, body) do
    path = Path.join(dir, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp findings(dir),
    do: SourceRules.findings([Gatehouse.SourceRules.TestCodeInLib], dir, "test_code_in_lib", [])

  @tag scenario: "testing/FR-928/S1"
  test "a lib module wrapped in a test-environment check is named; a kit file and an in-body branch are not",
       %{tmp_dir: dir} do
    put(dir, ".gatehouse.exs", @config)

    put(
      dir,
      "packages/a/lib/a/kit.ex",
      "# A kit.\nif Mix.env() == :test do\n  defmodule A.Kit do\n    def go, do: :ok\n  end\nend\n"
    )

    put(
      dir,
      "packages/a/lib/a/reversed.ex",
      "if :test == Mix.env() and Code.ensure_loaded?(Other) do\n  defmodule A.Reversed do\n  end\nend\n"
    )

    put(
      dir,
      "packages/a/lib/a/clock.ex",
      "defmodule A.Clock do\n  if Mix.env() == :test do\n    def now, do: 0\n  else\n    def now, do: 1\n  end\nend\n"
    )

    put(
      dir,
      "packages/a/test_kit/a/case.ex",
      "if Mix.env() == :test do\n  defmodule A.Case do\n  end\nend\n"
    )

    assert [kit, reversed] = findings(dir)
    assert %{file: "packages/a/lib/a/kit.ex", line: 2} = kit
    assert %{file: "packages/a/lib/a/reversed.ex", line: 1} = reversed
    assert kit.message =~ "test_kit/"
  end
end
