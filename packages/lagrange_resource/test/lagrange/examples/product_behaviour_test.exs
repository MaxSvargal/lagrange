defmodule Lagrange.Examples.ProductBehaviourTest do
  @moduledoc "`verification/FR-9114`: a product module is checked when its suite compiles."
  # protects: verification/FR-9114
  # Sync: compiles_modules -- compiles fixture modules into the node's one code server
  use ExUnit.Case, async: false

  @fx "Lagrange.Examples.ProductBehaviourTest.Fx"
  @callbacks """
    def tenant(_opts), do: %{id: Ecto.UUID.generate()}
    def actor(_kind, tenant), do: %{company_id: tenant.id}
    def tenant_state(tenant, _state), do: tenant
    def actor_kinds, do: [:clerk]
    def member, do: :clerk
  """

  setup_all do
    unless Code.ensure_loaded?(Module.concat([@fx, "Note"])) do
      # HalfProduct leaves out a callback its behaviour requires: the
      # compiler's warning about it is the point, so it is kept quiet.
      Code.with_diagnostics(fn ->
        Code.compile_string("""
        defmodule #{@fx}.Domain do
          use Ash.Domain, validate_config_inclusion?: false

          resources do
            allow_unregistered?(true)
          end
        end

        defmodule #{@fx}.Note do
          use Ash.Resource, domain: #{@fx}.Domain, data_layer: Ash.DataLayer.Ets

          ets do
            private?(true)
          end

          attributes do
            uuid_primary_key(:id)
            attribute(:tenant_id, :uuid, allow_nil?: false, public?: true)
          end

          actions do
            defaults([:read, create: [:tenant_id]])
          end
        end

        defmodule #{@fx}.HalfProduct do
          @behaviour Lagrange.Examples.Product
        #{@callbacks}
        end

        defmodule #{@fx}.LooseProduct do
        #{@callbacks}
          def tenant_states, do: [:active]
        end
        """)
      end)
    end

    :ok
  end

  defp fx(name), do: Module.concat([@fx, name])

  # Compiles a domain suite named `name` over `Note`, `product:` given when
  # `product` is; answers the raised error, or :compiled.
  defp compile_suite(name, product) do
    option = if product, do: "product: #{inspect(fx(product))},", else: ""

    Code.compile_string("""
    defmodule #{@fx}.#{name} do
      use Lagrange.Examples.Domain,
        domain: #{@fx}.Domain,
        resources: [#{@fx}.Note],
        #{option}
        register: false
    end
    """)

    :compiled
  rescue
    error -> error
  end

  defp companion(name),
    do: Module.concat([fx(name), "#{@fx}.Note" |> String.replace(".", ""), "Create"])

  @tag scenario: "verification/FR-9114/S1"
  test "a missing callback fails the compile" do
    assert %CompileError{} = error = compile_suite("HalfSuite", "HalfProduct")
    assert Exception.message(error) =~ inspect(fx("HalfProduct"))
    assert Exception.message(error) =~ "tenant_states/0"
    refute Code.ensure_loaded?(companion("HalfSuite"))
  end

  @tag scenario: "verification/FR-9114/S2"
  test "a module without the behaviour fails the compile" do
    assert %CompileError{} = error = compile_suite("LooseSuite", "LooseProduct")
    assert Exception.message(error) =~ inspect(fx("LooseProduct"))
    assert Exception.message(error) =~ "@behaviour Lagrange.Examples.Product"
    refute Code.ensure_loaded?(companion("LooseSuite"))
  end

  @tag scenario: "verification/FR-9114/S3"
  test "the configured module is checked too" do
    LagrangeTestKit.Config.with_config(:lagrange_resource, examples_product: fx("HalfProduct"))

    assert %CompileError{} = error = compile_suite("ConfiguredSuite", nil)
    assert Exception.message(error) =~ inspect(fx("HalfProduct"))
    assert Exception.message(error) =~ "tenant_states/0"
    refute Code.ensure_loaded?(companion("ConfiguredSuite"))
  end
end
