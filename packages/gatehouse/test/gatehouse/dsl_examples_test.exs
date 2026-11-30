defmodule Gatehouse.DslExamplesTest do
  @moduledoc """
  `verification/FR-1249`: every section and entity of a package's public
  Spark extension carries an example, and an internal one is exempt until a public DSL names it.
  """
  # protects: verification/FR-1249
  # Sync: compiles_modules -- compiles fixture modules into the node's one code server
  use ExUnit.Case, async: false

  alias Gatehouse.DslExamples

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
end
