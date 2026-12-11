defmodule Lagrange.Examples.SeededDrawsTest do
  @moduledoc "`verification/FR-9112`: a row or value the kit draws is the same on every run."
  # protects: verification/FR-9112
  # Sync: compiles_modules -- compiles fixture modules into the node's one code server
  use ExUnit.Case, async: false

  alias Lagrange.Examples.{Given, WithoutArgument}

  @fx "Lagrange.Examples.SeededDrawsTest.Fx"

  setup_all do
    unless Code.ensure_loaded?(Module.concat([@fx, "Doc"])) do
      Code.compile_string("""
      defmodule #{@fx}.Domain do
        use Ash.Domain, validate_config_inclusion?: false

        resources do
          allow_unregistered?(true)
        end
      end

      defmodule #{@fx}.Doc do
        use Ash.Resource, domain: #{@fx}.Domain, data_layer: Ash.DataLayer.Ets

        ets do
          private?(true)
        end

        attributes do
          uuid_primary_key(:id)
          attribute(:tenant_id, :uuid, allow_nil?: false, public?: true)
          attribute(:note, :string, allow_nil?: false, public?: true)
          attribute(:copies, :integer, allow_nil?: false, public?: true)
        end

        actions do
          defaults([:read])
        end
      end
      """)
    end

    :ok
  end

  @tag subject: "verification/FR-9112/a-seed-draws-the-same-values"
  test "two runs of one seed draw the same values, two seeds of one run do not" do
    resource = Module.concat([@fx, "Doc"])
    tenant = Given.base(:member, Lagrange.Resource.Test.ExamplesProduct).tenant

    product = Lagrange.Resource.Test.ExamplesProduct
    seed = fn -> Given.seed(resource, %{}, tenant, product) end
    [first, second] = for _run <- 1..2, do: Task.async(seed) |> Task.await()
    [third, fourth] = [seed.(), seed.()]

    assert first.id != second.id
    assert Map.take(first, [:note, :copies]) == Map.take(second, [:note, :copies])
    assert Map.take(first, [:note, :copies]) == Map.take(third, [:note, :copies])
    assert Map.take(third, [:note, :copies]) != Map.take(fourth, [:note, :copies])
  end

  @tag subject: "verification/FR-9112/an-argument-draw-is-seeded"
  test "two draws of an argument's values are equal" do
    attribute = %{type: Ash.Type.Integer, constraints: [min: 1, max: 1_000_000]}

    assert WithoutArgument.values(attribute, 2) == WithoutArgument.values(attribute, 2)
    assert length(WithoutArgument.values(attribute, 2)) == 2
  end

  # A draw such as "\b\n" (RESHER `StorageBin.archive/any_input`, seed 550717): the string type
  # trims it to "\b" on the way in, and the row holds the value as the type stores it.
  @tag subject: "verification/FR-9112/a-given-value-is-held-as-the-type-stores-it"
  test "a given string the type trims is held trimmed, not refused" do
    resource = Module.concat([@fx, "Doc"])
    product = Lagrange.Resource.Test.ExamplesProduct
    tenant = Given.base(:member, product).tenant

    assert %{note: "\b"} = Given.seed(resource, %{note: "\b\n"}, tenant, product)
  end
end
