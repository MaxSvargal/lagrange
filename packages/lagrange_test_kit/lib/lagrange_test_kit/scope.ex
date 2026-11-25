defmodule LagrangeTestKit.Scope do
  @moduledoc """
  The one scope of a test, built from its tags (`testing/FR-1269`):
  `@tag actor:` an actor kind of the product module, or `:system`, and
  `@tag tenant:` one of its tenant states. Without them the test gets the
  product's default tenant and its member. A case built with
  `use LagrangeTestKit.DataCase, scope: Product` puts `tenant`, `actor` and
  `scope` into each test's context; an action, a seed and an examples row
  take it as `scope:` in place of `tenant:`, `actor:` and `authorize?:`.
  `:system` is the only kind whose scope turns authorization off.

  The product module answers `tenant/1`, `tenant_state/2`, `actor/2`,
  `member/0`, `actor_kinds/0` and `tenant_states/0`, and may answer
  `scope/2`, what an action takes for a tenant and an actor (a map of the
  tenant's id and the actor without it).
  """
  @moduledoc tier: :public

  @enforce_keys [:product, :kind, :tenant, :actor, :scope]
  defstruct [:product, :kind, :tenant, :actor, :scope]

  @type t :: %__MODULE__{
          product: module(),
          kind: atom(),
          tenant: term(),
          actor: term(),
          scope: term()
        }

  @doc "The context of a test with `tags`: its `tenant`, `actor` and `scope`."
  @spec context(map(), module()) :: %{tenant: term(), actor: term(), scope: t()}
  def context(tags, product) do
    tenant = tenant(product, Map.get(tags, :tenant))
    scope = build(product, Map.get(tags, :actor, :member), tenant)
    %{tenant: scope.tenant, actor: scope.actor, scope: scope}
  end

  @doc """
  A scope in `tenant` for an actor of `kind`: `:member` is the product's
  member kind, `:system` no actor with authorization off.
  """
  @spec build(module(), atom(), term()) :: t()
  def build(product, kind, tenant) do
    actor = actor(product, kind, tenant)
    scope = %{product: product, kind: kind, tenant: tenant, actor: actor}
    struct!(__MODULE__, Map.put(scope, :scope, scoped(product, tenant, actor)))
  end

  @doc "The tenant of `scope`, as an action of it names one."
  @spec tenant_of(term()) :: term()
  def tenant_of(scope), do: Ash.Scope.to_opts(scope)[:tenant]

  defp tenant(product, nil), do: product.tenant([])

  defp tenant(product, state) do
    known!(product, :tenant, state, product.tenant_states())
    product.tenant_state(product.tenant([]), state)
  end

  defp actor(_product, :system, _tenant), do: nil
  defp actor(_product, :anonymous, _tenant), do: nil
  defp actor(product, :member, tenant), do: product.actor(product.member(), tenant)

  defp actor(product, kind, tenant) do
    known!(product, :actor, kind, product.actor_kinds())
    product.actor(kind, tenant)
  end

  defp known!(product, tag, name, names) do
    unless name in names do
      raise ArgumentError,
            "#{tag}: #{inspect(name)} is none of #{inspect(product)}'s: #{inspect(names)}"
    end
  end

  defp scoped(product, tenant, actor) do
    if Code.ensure_loaded?(product) and function_exported?(product, :scope, 2),
      do: product.scope(tenant, actor),
      else: %{tenant: tenant.id, actor: actor}
  end

  defimpl Ash.Scope.ToOpts do
    def get_actor(%{scope: scope}), do: Ash.Scope.ToOpts.get_actor(scope)
    def get_tenant(%{scope: scope}), do: Ash.Scope.ToOpts.get_tenant(scope)
    def get_context(%{scope: scope}), do: Ash.Scope.ToOpts.get_context(scope)
    def get_tracer(%{scope: scope}), do: Ash.Scope.ToOpts.get_tracer(scope)
    def get_authorize?(%{kind: :system}), do: {:ok, false}
    def get_authorize?(%{scope: scope}), do: Ash.Scope.ToOpts.get_authorize?(scope)
  end
end
