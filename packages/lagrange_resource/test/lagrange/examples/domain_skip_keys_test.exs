defmodule Lagrange.Examples.DomainSkipKeysTest do
  @moduledoc "`verification/FR-059`: a `{resource, action, example}` skip names a derived example of its action."
  # protects: verification/FR-059
  # Sync: compiles_modules -- compiles fixture modules into the node's one code server
  use ExUnit.Case, async: false

  alias Lagrange.Examples.Domain

  @fx "Lagrange.Examples.DomainSkipKeysTest.Fx"
  @product Lagrange.Resource.Test.ExamplesProduct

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
          attribute(:title, :string, allow_nil?: false, public?: true)
        end

        actions do
          defaults([:read])

          update :update do
            require_atomic?(false)
            accept([:title])
          end
        end
      end
      """)
    end

    :ok
  end

  defp plan(skip) do
    Domain.plan(Module.concat([@fx, "Domain"]), Lagrange.Examples.DomainSkipKeysTest,
      resources: [Module.concat([@fx, "Doc"])],
      product: @product,
      skip: skip
    )
  end

  defp doc, do: Module.concat([@fx, "Doc"])

  @tag subject: "verification/FR-9113/a-skip-key-drops-only-its-derived-example"
  test "a key naming a derived example drops only that example" do
    {suites, _unbuildable, skipped} = plan([{{doc(), :update, :missing_row}, "reason"}])

    assert Enum.any?(skipped, fn {key, reason} -> key =~ "missing_row" and reason == "reason" end)

    names =
      for {_name, {_resource, :update}, examples} <- suites, meta <- examples, do: meta.name

    assert :generated in names
    refute :missing_row in names
  end

  @tag subject: "verification/FR-9113/a-skip-key-naming-no-derived-example-raises"
  test "a key naming no derived example of the action raises" do
    error =
      assert_raise ArgumentError, fn -> plan([{{doc(), :update, :no_such}, "reason"}]) end

    assert error.message =~ "names no derived example"
    assert error.message =~ ":missing_row"
  end

  @tag subject: "verification/FR-9113/the-base-example-is-not-skippable"
  test "a key naming the base example raises and points to the action key" do
    error =
      assert_raise ArgumentError, fn -> plan([{{doc(), :update, :generated}, "reason"}]) end

    assert error.message =~ "names the base example"
    assert error.message =~ "skip the whole action"
  end
end
