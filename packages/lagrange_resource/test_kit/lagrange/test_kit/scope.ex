if Mix.env() == :test do
  defmodule Lagrange.TestKit.Scope do
    @moduledoc """
    One tenant and actor per test (`testing/FR-1266`). `use
    Lagrange.TestKit.Scope` in a case template, or a test module, adds a
    `setup` that builds a tenant and an actor through the product module
    (`verification/FR-1233`), of the kind `@tag actor:` names (`:system`
    turns authorization off) or the product's member, in the state `@tag
    tenant:` names (`testing/FR-1269`), and puts `tenant`, `actor` and `scope` into the test's
    context. `scope` is the kit's `LagrangeTestKit.Scope`, so an action takes it as
    `scope: scope`; `as/2` is the same tenant for another kind, `elsewhere/1`
    another tenant. `build/3` seeds a record in the context's tenant.

    Nothing is set process-wide: an action called with no `scope:`,
    `tenant:` or `actor:` keeps its own refusal. `product:` names the product
    module.
    """
    @moduledoc tier: :public

    use Boundary, top_level?: true, check: [in: false, out: false]

    alias Lagrange.Examples.{Given, Product}

    @type t :: LagrangeTestKit.Scope.t()

    defmacro __using__(opts) do
      quote do
        import Lagrange.TestKit.Scope, only: [as: 2, elsewhere: 1, build: 3]

        setup tags do
          Lagrange.TestKit.Scope.context(tags, unquote(opts))
        end
      end
    end

    @doc "The context a test's `setup` returns: `tenant`, `actor` and `scope`."
    @spec context(map(), keyword()) :: map()
    def context(tags, opts \\ []) do
      product = Product.impl(opts[:product])
      built = LagrangeTestKit.Scope.context(tags, product).scope
      scope = new(product, built.kind, built.tenant, built.actor)
      %{tenant: scope.tenant, actor: scope.actor, scope: scope}
    end

    @doc "A scope in `scope`'s tenant for an actor of `kind`."
    @spec as(t(), atom()) :: t()
    def as(%{product: product, tenant: tenant}, kind), do: new(product, kind, tenant)

    @doc "A scope of a fresh tenant, for an actor of the same kind."
    @spec elsewhere(t()) :: t()
    def elsewhere(%{product: product, kind: kind}), do: new(product, kind, product.tenant([]))

    @doc "Seeds `resource` with `attributes` in the tenant of the test's `context`."
    @spec build(map(), module(), map() | keyword()) :: struct()
    def build(%{scope: %{tenant: tenant}}, resource, attributes),
      do: Given.seed(resource, Map.new(attributes), tenant)

    defp new(product, :system, tenant), do: new(product, :system, tenant, nil)

    defp new(product, kind, tenant),
      do: new(product, kind, tenant, Product.actor!(product, kind, tenant))

    defp new(product, kind, tenant, actor) do
      # The kit is an optional dependency, so its struct is built when it runs.
      struct!(LagrangeTestKit.Scope,
        product: product,
        kind: kind,
        tenant: tenant,
        actor: actor,
        scope: Product.scope(product, tenant, actor)
      )
    end
  end
end
