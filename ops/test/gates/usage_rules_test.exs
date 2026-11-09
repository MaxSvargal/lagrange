defmodule Ops.Gates.UsageRulesTest do
  @moduledoc "`testing/FR-294`: every package ships its usage rules, and every DSL its cheat sheet alias."
  use ExUnit.Case, async: true

  alias Ops.Gates.SourceRules

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp put(dir, rel, body) do
    path = Path.join(dir, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  @tag scenario: "testing/FR-294/S1"
  test "a package with a lib/ and no usage rules is named", %{tmp_dir: dir} do
    SourceRules.load()
    put(dir, "packages/ruled/lib/ruled.ex", "defmodule Ruled do\nend\n")
    put(dir, "packages/ruled/usage-rules.md", "# Ruled\n")
    put(dir, "packages/bare/lib/bare.ex", "defmodule Bare do\nend\n")
    put(dir, "packages/no_lib/mix.exs", "")

    assert [%{file: "packages/bare", message: message}] =
             SourceRules.findings(dir, "package_usage_rules")

    assert message =~ "usage-rules.md"
  end

  @tag scenario: "testing/FR-294/S2"
  test "a Spark extension in a package without a cheat sheet alias is named", %{tmp_dir: dir} do
    SourceRules.load()

    extension = """
    defmodule Outer do
      defmodule Dsl do
        use Spark.Dsl.Extension, sections: []
      end
    end
    """

    put(dir, "packages/listed/lib/dsl.ex", extension)

    put(
      dir,
      "packages/listed/mix.exs",
      ~s|[cheat_sheets: ["spark.cheat_sheets --extensions Outer.Dsl"]]|
    )

    put(dir, "packages/unlisted/lib/dsl.ex", extension)
    put(dir, "packages/unlisted/mix.exs", "[]")

    assert [%{file: "packages/unlisted/lib/dsl.ex", line: 3, message: message}] =
             SourceRules.findings(dir, "dsl_cheat_sheets")

    assert message =~ "packages/unlisted defines the Spark extension Outer.Dsl"
  end
end
