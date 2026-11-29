defmodule Gatehouse.SourceRules.NewExportsTest do
  use ExUnit.Case, async: true

  alias Gatehouse.SourceRules

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @limits """
  defmodule Pkg.Limits do
    @thresholds [1, 2]

    def old_uncalled, do: :ok
  end
  """

  defp put(dir, rel, body) do
    path = Path.join(dir, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp git(dir, args), do: {_, 0} = System.cmd("git", args, cd: dir, stderr_to_stdout: true)

  defp repo(dir) do
    put(
      dir,
      ".gatehouse.exs",
      ~s([package_surface: [packages: "packages/*", consumers: ["packages/*"]]]\n)
    )

    put(dir, "packages/pkg/mix.exs", "defmodule Pkg.MixProject do\nend\n")
    put(dir, "packages/pkg/lib/pkg/limits.ex", @limits)
    git(dir, ["init", "-b", "main", "-q"])
    git(dir, ["add", "-A"])
    git(dir, ["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-qm", "base"])
  end

  defp findings(dir),
    do: SourceRules.findings([Gatehouse.SourceRules.NewExports], dir, "new_exports", [])

  defp add_thresholds(dir) do
    put(
      dir,
      "packages/pkg/lib/pkg/limits.ex",
      String.replace(
        @limits,
        "  def old_uncalled",
        "  def thresholds, do: @thresholds\n\n  def old_uncalled"
      )
    )

    put(
      dir,
      "packages/pkg/test/limits_test.exs",
      "defmodule Pkg.LimitsTest do\n  def t, do: Pkg.Limits.thresholds()\nend\n"
    )
  end

  @tag subject: "testing/FR-306/S1/an-uncalled-new-function-fails"
  test "a new attribute getter only a test calls fails, naming it with the hint", %{tmp_dir: dir} do
    repo(dir)
    add_thresholds(dir)

    assert [%{file: "packages/pkg/lib/pkg/limits.ex", line: 4, message: message}] = findings(dir)
    assert message =~ "Pkg.Limits.thresholds/0"
    assert message =~ "assert the behaviour the attribute drives"
  end

  @tag subject: "testing/FR-306/S2/a-called-new-function-passes"
  test "a caller in another module's lib code passes", %{tmp_dir: dir} do
    repo(dir)
    add_thresholds(dir)

    put(
      dir,
      "packages/pkg/lib/pkg/gate.ex",
      "defmodule Pkg.Gate do\n  @doc false\n  def go, do: Pkg.Limits.thresholds()\nend\n"
    )

    assert findings(dir) == []
  end

  @tag subject: "testing/FR-306/S3/existing-code-is-not-judged"
  test "a diff that touches an old uncalled function and adds none passes", %{tmp_dir: dir} do
    repo(dir)
    put(dir, "packages/pkg/lib/pkg/limits.ex", String.replace(@limits, "do: :ok", "do: :changed"))

    assert findings(dir) == []
  end

  @tag subject: "Gatehouse.SourceRules.NewExports/a-moved-file-is-not-new"
  test "a file moved into another package keeps its old functions unjudged", %{tmp_dir: dir} do
    repo(dir)
    put(dir, "packages/other/mix.exs", "defmodule Other.MixProject do\nend\n")
    File.mkdir_p!(Path.join(dir, "packages/other/lib/pkg"))
    git(dir, ["mv", "packages/pkg/lib/pkg/limits.ex", "packages/other/lib/pkg/limits.ex"])

    assert findings(dir) == []
  end

  test "a new uncalled function fails with the hide-it hint unless the usage rules name it",
       %{tmp_dir: dir} do
    repo(dir)

    put(
      dir,
      "packages/pkg/lib/pkg/extra.ex",
      "defmodule Pkg.Extra do\n  def lonely(x), do: x\nend\n"
    )

    assert [%{message: message}] = findings(dir)
    assert message =~ "Pkg.Extra.lonely/1"
    assert message =~ "make it `defp`, add `@doc false`, or name it in usage-rules.md"

    put(dir, "packages/pkg/usage-rules.md", "- Call `Extra.lonely/1` to keep a value.\n")
    assert findings(dir) == []
  end
end
