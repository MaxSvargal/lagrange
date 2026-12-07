defmodule Gatehouse.DslExamplesTest do
  @moduledoc """
  `verification/FR-1249`: every section and entity of a package's public
  Spark extension carries an example, and an internal one is exempt until a public DSL names it.
  `verification/FR-1250`: a DSL package's usage rules keep one part written
  from its extensions' docs and examples; the hand part is kept as it is.
  """
  # protects: verification/FR-1249, verification/FR-1250
  # Sync: compiles_modules -- compiles fixture modules into the node's one code server
  use ExUnit.Case, async: false

  alias Gatehouse.{DslExamples, DslRules}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @fixtures """
  defmodule Gatehouse.DslExamplesTest.Target do
    defstruct [:name, __spark_metadata__: nil]
  end

  defmodule Gatehouse.DslExamplesTest.Bare do
    @moduledoc "A public extension with no example."
    @moduledoc tier: :extension

    @nested %Spark.Dsl.Entity{name: :field, target: Gatehouse.DslExamplesTest.Target}

    @form %Spark.Dsl.Entity{
      name: :form,
      target: Gatehouse.DslExamplesTest.Target,
      examples: ["form :invoice"],
      entities: [fields: [@nested]]
    }

    @inner %Spark.Dsl.Section{name: :inner, examples: [""]}
    @outer %Spark.Dsl.Section{name: :outer, examples: ["outer do\\nend"], sections: [@inner], entities: [@form]}

    use Spark.Dsl.Extension, sections: [@outer]
  end

  defmodule Gatehouse.DslExamplesTest.Internal do
    @moduledoc "The same entity, internal."
    @moduledoc tier: :internal

    use Spark.Dsl.Extension,
      sections: [%Spark.Dsl.Section{name: :outer, entities: [%Spark.Dsl.Entity{name: :form, target: Gatehouse.DslExamplesTest.Target}]}]
  end

  defmodule Gatehouse.DslExamplesTest.Public do
    @moduledoc "A public DSL of the internal extension."
    @moduledoc tier: :extension

    use Spark.Dsl, default_extensions: [extensions: [Gatehouse.DslExamplesTest.Internal]]
  end

  defmodule Gatehouse.DslExamplesTest.Private do
    @moduledoc "An internal DSL of it."
    @moduledoc tier: :internal

    use Spark.Dsl, default_extensions: [extensions: [Gatehouse.DslExamplesTest.Internal]]
  end
  """

  setup_all do
    dir = Path.join(System.tmp_dir!(), "dsl-examples-#{System.unique_integer([:positive])}")
    File.mkdir_p!(dir)
    on_exit(fn -> File.rm_rf!(dir) end)
    docs = Code.get_compiler_option(:docs)
    Code.put_compiler_option(:docs, true)

    beams =
      try do
        for {module, beam} <- Code.compile_string(@fixtures), into: %{} do
          path = Path.join(dir, "#{module}.beam")
          File.write!(path, beam)
          {module |> inspect() |> String.split(".") |> List.last(), path}
        end
      after
        Code.put_compiler_option(:docs, docs)
      end

    {:ok, beams: beams}
  end

  defp messages(beams, name),
    do: "kit" |> DslExamples.check([beams[name]]) |> Enum.map(&Gatehouse.Finding.describe/1)

  @tag scenario: "verification/FR-1249/S1"
  @tag subject: "verification/FR-1249/S1/an-entity-without-an-example"
  test "a nested entity and a section with a blank example are named with package and extension",
       %{
         beams: beams
       } do
    assert [section, entity] = beams |> messages("Bare") |> Enum.sort()

    for message <- [section, entity] do
      assert message =~ "kit"
      assert message =~ "Gatehouse.DslExamplesTest.Bare"
    end

    text = section <> "\n" <> entity
    assert text =~ "section outer.inner"
    assert text =~ "entity outer.form.field"
  end

  @tag scenario: "verification/FR-1249/S2"
  @tag subject: "verification/FR-1249/S2/an-internal-extension"
  test "an internal extension is exempt", %{beams: beams} do
    assert messages(beams, "Internal") == []
  end

  @tag scenario: "verification/FR-1249/S3"
  @tag subject: "verification/FR-1249/S3/an-internal-extension-of-a-public-dsl"
  test "an internal extension a public DSL names is public, wherever the DSL is", %{beams: beams} do
    named = DslExamples.named([beams["Public"]])

    messages =
      "kit"
      |> DslExamples.check([beams["Internal"]], named)
      |> Enum.map(&Gatehouse.Finding.describe/1)

    assert [entity, section] = Enum.sort(messages)
    assert entity =~ "kit"
    assert entity =~ "Gatehouse.DslExamplesTest.Internal"
    assert entity =~ "entity outer.form"
    assert section =~ "section outer"
  end

  @tag scenario: "verification/FR-1249/S3"
  @tag subject: "verification/FR-1249/S3/an-internal-dsl"
  test "an internal DSL makes no extension public", %{beams: beams} do
    assert DslExamples.named([beams["Private"]]) == []
  end

  @fixture """
  defmodule Gatehouse.DslExamplesTest.Forms do
    @moduledoc "Printed forms."
    @form %Spark.Dsl.Entity{
      name: :form,
      describe: "A printed form (`fixture-forms/FR-1`, `fixture-forms/FR-2`). It is checked.",
      target: Gatehouse.DslExamplesTest.Target,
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
