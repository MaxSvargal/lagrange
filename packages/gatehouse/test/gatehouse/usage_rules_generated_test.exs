defmodule Gatehouse.UsageRulesGeneratedTest do
  @moduledoc """
  `verification/FR-1250`: a DSL package's usage rules keep one part written
  from its extensions' docs and examples; the hand part is kept as it is.
  """
  # protects: verification/FR-1250
  # Sync: compiles_modules -- compiles fixture modules into the node's one code server
  use ExUnit.Case, async: false

  alias Gatehouse.DslRules

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @fixture """
  defmodule Gatehouse.UsageRulesGeneratedTest.Target do
    defstruct [:name, __spark_metadata__: nil]
  end

  defmodule Gatehouse.UsageRulesGeneratedTest.Forms do
    @moduledoc "Printed forms."
    @form %Spark.Dsl.Entity{
      name: :form,
      describe: "A printed form (`fixture-forms/FR-1`, `fixture-forms/FR-2`). It is checked.",
      target: Gatehouse.UsageRulesGeneratedTest.Target,
      examples: ["form :invoice, size: :a4"]
    }

    use Spark.Dsl.Extension,
      sections: [%Spark.Dsl.Section{name: :forms, describe: "The resource's forms.", entities: [@form]}]
  end
  """

  @hand "# Kit\n\n- A rule of the hand part.  \n\ttabbed\n\n"
  @below "\n## More\n\nNo newline at the end"

  setup_all do
    Code.compile_string(@fixture)
    {:ok, extensions: [Module.concat(__MODULE__, "Forms")]}
  end

  defp rules(root, text) do
    path = Path.join(root, "packages/kit/usage-rules.md")
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, text)
    path
  end

  @tag scenario: "verification/FR-1250/S1"
  @tag subject: "verification/FR-1250/S1/a-new-entity-lags-the-rules"
  test "a part that lags the extension fails naming the package and the fix", %{
    tmp_dir: root,
    extensions: extensions
  } do
    start = DslRules.part([]) |> String.split("\n") |> hd()
    rules(root, @hand <> start <> "\n\nold\n\n<!-- dsl:end -->\n" <> @below)

    assert [finding] = DslRules.check(root, [{"packages/kit", extensions}])
    assert finding.file == "packages/kit/usage-rules.md"
    assert finding.message =~ "packages/kit"
    assert finding.message =~ "mix gatehouse.dsl_rules --write"
  end

  @tag scenario: "verification/FR-1250/S2"
  @tag subject: "verification/FR-1250/S2/regeneration-keeps-the-hand-part"
  test "a write shows the new entity and its example and keeps every line outside the markers", %{
    tmp_dir: root,
    extensions: extensions
  } do
    path = rules(root, @hand <> DslRules.part([]) <> @below)
    assert DslRules.write(root, [{"packages/kit", extensions}]) == ["packages/kit/usage-rules.md"]

    text = File.read!(path)
    assert text =~ "form :invoice, size: :a4"
    assert text =~ "`forms.form`"
    assert text =~ "A printed form.\n"
    refute text =~ "fixture-forms"

    [before, rest] = String.split(text, "<!-- dsl:start", parts: 2)
    [_part, later] = String.split(rest, "<!-- dsl:end -->\n", parts: 2)
    assert before == @hand
    assert later == @below

    assert DslRules.check(root, [{"packages/kit", extensions}]) == []
    assert DslRules.write(root, [{"packages/kit", extensions}]) == []
  end

  @tag subject: "verification/FR-1250/the-first-part"
  test "rules with no part gain it at the end, and a package with no extension keeps none", %{
    tmp_dir: root,
    extensions: extensions
  } do
    path = rules(root, "# Kit\n")
    assert DslRules.check(root, [{"packages/kit", []}]) == []
    assert [_lags] = DslRules.check(root, [{"packages/kit", extensions}])
    DslRules.write(root, [{"packages/kit", extensions}])
    assert String.starts_with?(File.read!(path), "# Kit\n\n<!-- dsl:start")
  end
end
