defmodule Lagrange.Examples.DerivedIdentityTest do
  @moduledoc "`verification/FR-1403`: a derived example does not collide with its base's rows."
  # protects: verification/FR-1403
  # Sync: compiles_modules -- compiles fixture modules into the node's one code server
  use ExUnit.Case, async: false

  alias Lagrange.Examples.{Derive, Domain}

  @fx "Lagrange.Examples.DerivedIdentityTest.Fx"

  setup_all do
    unless Code.ensure_loaded?(Module.concat([@fx, "DocSuite"])) do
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
          attribute(:title, :string, allow_nil?: false, public?: true)
          attribute(:status, :atom, public?: true, constraints: [one_of: [:open, :closed]])
        end

        identities do
          identity(:unique_title, [:title], eager_check?: true, pre_check_with: #{@fx}.Domain)
        end

        actions do
          defaults([:read])

          update :update do
            require_atomic?(false)
            accept([:title])
          end
        end
      end

      defmodule #{@fx}.DocSuite do
        use Lagrange.Examples.Domain,
          domain: #{@fx}.Domain,
          resources: [#{@fx}.Doc],
          product: Lagrange.Resource.Test.ExamplesProduct,
          register: false
      end
      """)
    end

    :ok
  end

  defp fx(name), do: Module.concat([@fx, name])

  defp companion,
    do: Module.concat([fx("DocSuite"), "#{@fx}.Doc" |> String.replace(".", ""), "Update"])

  # A written base names the identity of its row, as a hand-made example does.
  defmodule Written do
    @fx "Lagrange.Examples.DerivedIdentityTest.Fx"

    def __lagrange_examples__,
      do: %{subject: {Module.concat([@fx, "Doc"]), :update}, examples: []}

    def __lagrange_example__(:written),
      do: %{
        given: [row: {Module.concat([@fx, "Doc"]), %{title: "fixed"}}],
        input: %{title: "fixed"}
      }
  end

  @tag scenario: "verification/FR-1403/S1"
  test "the base and its missing_row example pass in one test" do
    companion = companion()
    assert :ok = Domain.run(companion, :generated, %{})
    assert :ok = Domain.run(companion, :missing_row, %{})
  end

  @tag subject: "verification/FR-1403/a-given-row-identity-is-unique"
  test "a row the base names by identity is unique in the derived example" do
    meta = %{derived: {:written, :missing}, on: :row}
    assert %{given: [row: {_resource, %{title: :unique}}]} = Derive.values(Written, meta)
  end

  @tag subject: "verification/FR-1403/an-input-identity-is-unique"
  test "an input identity the base names is unique in the derived example" do
    meta = %{derived: {:written, :missing}, on: :row}
    assert %{input: %{title: title}} = Derive.values(Written, meta)
    assert title != "fixed"
  end

  @tag scenario: "verification/FR-1403/S2"
  test "a derived change keeps the identity value it sets" do
    meta = %{derived: {:written, {:record, :title, "set-by-change"}}, on: :row}

    assert %{given: [row: {_resource, %{title: "set-by-change"}}]} =
             Derive.values(Written, meta)

    meta = %{derived: {:written, {:input, :title, "set-by-change"}}, on: :row}
    assert %{input: %{title: "set-by-change"}} = Derive.values(Written, meta)
  end
end
