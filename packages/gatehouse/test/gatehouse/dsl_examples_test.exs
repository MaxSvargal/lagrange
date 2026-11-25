defmodule Gatehouse.DslExamplesTest do
  @moduledoc """
  `verification/FR-1249`: every section and entity of a package's public
  Spark extension carries an example, and an internal one is exempt.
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
end
