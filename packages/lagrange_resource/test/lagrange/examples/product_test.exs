defmodule Lagrange.Examples.ProductTest do
  @moduledoc "`verification/FR-1233`: a product's derived examples use its own tenants and actors."
  # Sync: compiles_modules -- compiles fixture modules into the node's one code server
  use ExUnit.Case, async: false

  alias Lagrange.Examples.{Given, Info, Runner}
  alias Lagrange.Resource.Test.ExamplesProduct
  alias Lagrange.Resource.Test.ExamplesProduct.{Clerk, Company}

  @fx "Lagrange.Examples.ProductTest.Fx"

  setup_all do
    unless Code.ensure_loaded?(Module.concat([@fx, "Suite"])) do
      Code.compile_string("""
      defmodule #{@fx}.Entry do
        use Ash.Resource,
          domain: #{@fx}.Domain,
          data_layer: Ash.DataLayer.Ets,
          authorizers: [Ash.Policy.Authorizer],
          extensions: [Lagrange.Resource, Lagrange.Resource.Verification]

        ets do
          private?(true)
        end

        tenant_isolation do
          isolated?(true)
        end

        attributes do
          uuid_primary_key(:id)
          attribute(:tenant_id, :uuid, allow_nil?: false, public?: true)
          attribute(:title, :string, allow_nil?: false, public?: true)
        end

        actions do
          defaults([:read])

          create :record do
            accept([:tenant_id, :title])
          end
        end

        policies do
          policy action_type(:create) do
            authorize_if(Lagrange.Resource.Test.ExamplesProduct.ClerkOfRow)
          end

          policy action_type(:read) do
            authorize_if(expr(tenant_id == ^actor(:company_id)))
          end
        end
      end

      defmodule #{@fx}.Domain do
        use Ash.Domain, validate_config_inclusion?: false

        resources do
          resource(#{@fx}.Entry)
        end
      end

      defmodule #{@fx}.Suite do
        use Lagrange.Examples.Domain,
          domain: #{@fx}.Domain,
          product: Lagrange.Resource.Test.ExamplesProduct,
          register: false
      end

      defmodule #{@fx}.MatrixSuite do
        use ExUnit.Case, register: false
        use Lagrange.Examples.Matrix, domain: #{@fx}.Domain, product: Lagrange.Resource.Test.ExamplesProduct
      end

      defmodule #{@fx}.Missing do
        @behaviour Lagrange.Examples.Product
        defdelegate tenant(opts), to: Lagrange.Resource.Test.ExamplesProduct
        def actor(:auditor, _tenant), do: raise("auditors are not seeded")
        defdelegate actor_kinds, to: Lagrange.Resource.Test.ExamplesProduct
        defdelegate tenant_states, to: Lagrange.Resource.Test.ExamplesProduct
        defdelegate tenant_state(tenant, state), to: Lagrange.Resource.Test.ExamplesProduct
        def member, do: :auditor
      end

      defmodule #{@fx}.AuditedRecord do
        use Lagrange.Examples,
          for: {#{@fx}.Entry, :record},
          product: #{@fx}.Missing,
          register: false

        example :audited do
          actor(:auditor)
          input(tenant_id: {:given, :tenant, :id}, title: "seen")
          outcome(:forbidden)
        end

        example :another_tenant do
          actor(:other_tenant)
          input(tenant_id: {:given, :tenant, :id}, title: "seen")
          outcome(:forbidden)
        end
      end
      """)
    end

    %{entry: Module.concat([@fx, "Entry"]), suite: Module.concat([@fx, "Suite"])}
  end

  defp companion(suite, resource, action),
    do:
      Module.concat([
        suite,
        resource |> Module.split() |> Enum.join(),
        Macro.camelize("#{action}")
      ])

  @tag subject: "testing/FR-1271/a-derived-test-carries-its-declaration"
  test "a derived example and a derived matrix carry their declaration as a tag",
       %{entry: entry, suite: suite} do
    for module <- [companion(suite, entry, :record), Module.concat([@fx, "MatrixSuite"])] do
      tags = for test <- module.__ex_unit__().tests, do: test.tags
      assert [_ | _] = tags
      for tag <- tags, do: assert(tag.derived == inspect(entry))
    end
  end

  @tag scenario: "verification/FR-1233/S1"
  test "a product's own member runs the base, and another company's clerk is refused",
       %{entry: entry, suite: suite} do
    companion = companion(suite, entry, :record)

    assert Info.product(companion) == ExamplesProduct
    assert %{actor: :member} = Info.example(companion, :generated)
    assert %{outcome: :forbidden, actor: :other_tenant} = Info.example(companion, :another_tenant)

    assert :ok = Runner.run(companion, :generated, %{})
    assert :ok = Runner.run(companion, :another_tenant, %{})

    built = Given.base(:member, ExamplesProduct)
    assert %Clerk{role: :clerk, company_id: company} = built.actor
    assert %Company{id: ^company} = built.tenant
  end

  @tag scenario: "verification/FR-1233/S2"
  test "with no product module of its own, the one :lagrange_kernel names serves" do
    LagrangeTestKit.Config.without_config(:lagrange_resource, [:examples_product])
    LagrangeTestKit.Config.with_config(:lagrange_kernel, examples_product: ExamplesProduct)

    assert Lagrange.Examples.Product.impl() == ExamplesProduct
    assert %Clerk{role: :clerk} = Given.base(:member).actor

    LagrangeTestKit.Config.without_config(:lagrange_kernel, [:examples_product])

    assert_raise ArgumentError, ~r/no examples product/, fn ->
      Lagrange.Examples.Product.impl()
    end
  end

  @tag scenario: "verification/FR-1233/S3"
  test "an actor kind the product cannot build fails naming the kind and the callback" do
    companion = Module.concat([@fx, "AuditedRecord"])

    error = assert_raise ArgumentError, fn -> Runner.run(companion, :audited, %{}) end
    assert error.message =~ ":auditor"
    assert error.message =~ "actor/2"

    error = assert_raise ArgumentError, fn -> Runner.run(companion, :another_tenant, %{}) end
    assert error.message =~ ":auditor"
  end
end
