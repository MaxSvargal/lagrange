if Mix.env() == :test do
  defmodule Lagrange.Examples.Product do
    @moduledoc """
    The product module the derived examples build their tenants and actors
    through (`verification/FR-1233`): a fresh tenant, an actor of a named kind
    in a tenant, and a tenant put into a named state. A product names it once,
    `config :lagrange_resource, examples_product: Mod`, or per suite with
    `product: Mod` on `use Lagrange.Examples.Domain`. Without one, the
    platform's accounts are used (`Lagrange.Examples.Product.Platform`).

    The kit's `:member` kind is the kind `member/0` names, `:anonymous` is no
    actor and `:other_tenant` is the member of a fresh tenant.
    """
    @moduledoc tier: :extension

    @doc "A fresh tenant."
    @callback tenant(opts :: keyword()) :: struct()

    @doc "An actor of `kind` in `tenant`."
    @callback actor(kind :: atom(), tenant :: struct()) :: term()

    @doc "`tenant` put into `state`."
    @callback tenant_state(tenant :: struct(), state :: atom()) :: struct()

    @doc "The actor kinds the product has."
    @callback actor_kinds() :: [atom()]

    @doc "The tenant states the product has."
    @callback tenant_states() :: [atom()]

    @doc "The actor kind a base example runs as."
    @callback member() :: atom()

    @doc "The scope an action runs in; `%Lagrange.Scope{}` when not given."
    @callback scope(tenant :: struct(), actor :: term()) :: term()

    @doc "Checks the test's database sandbox out, as `tags` ask; nothing when not given."
    @callback sandbox(tags :: map()) :: term()

    @doc """
    An actor of `kind` in `tenant` built without the database, for the
    compile-time `Ash.can?` that skips a refused base; `nil` skips nothing.
    """
    @callback stub(kind :: atom()) :: {tenant :: struct(), actor :: term()} | nil

    @doc """
    The locales the product ships, its source locale first, for the derived
    constraint refusals' messages (`verification/FR-1235`); none when not given.
    """
    @callback locales() :: [String.t()]

    @doc """
    `msgid` with `bindings` in `locale`, as `Gettext`'s `lgettext` answers it:
    `{:default, text}` when the locale has no translation.
    """
    @callback translate(locale :: String.t(), msgid :: String.t(), bindings :: map()) ::
                {:ok, String.t()} | {:default, String.t()}

    @doc """
    The uuid arguments that name a row of a tenant resource, as `{resource,
    action, argument, destination}`, for the `another_tenant_reference`
    examples (`verification/FR-1588`): an argument a change turns into a
    relation is not visible to `Ash.Resource.Info`; none when not given.
    """
    @callback references() :: [{module(), atom(), atom(), module()}]

    @optional_callbacks scope: 2, sandbox: 1, stub: 1, locales: 0, translate: 3, references: 0

    @doc "The product module of `companion`, else the configured one, else the platform's."
    @spec impl(module() | nil) :: module()
    def impl(companion \\ nil) do
      if companion && Code.ensure_loaded?(companion) &&
           function_exported?(companion, :__lagrange_product__, 0),
         do: companion.__lagrange_product__(),
         else: configured()
    end

    defp configured,
      do:
        Lagrange.Config.get_env(:lagrange_resource, :examples_product, nil) ||
          Lagrange.Examples.Product.Platform

    @doc "A fresh tenant of `product`; a raise names the callback."
    @spec tenant(module(), keyword()) :: struct()
    def tenant(product, opts \\ []), do: call(product, :tenant, [opts], "the tenant")

    @doc "`tenant` in `state`; a raise names the state and the callback."
    @spec tenant_state(module(), struct(), atom()) :: struct()
    def tenant_state(product, tenant, state),
      do: call(product, :tenant_state, [tenant, state], "tenant state #{inspect(state)}")

    @doc """
    The actor of the kit's `kind` and its scope in `tenant`: `:member` is the
    product's member, `:anonymous` no actor, `:other_tenant` the member of a
    fresh tenant. A raise names the kind and the callback.
    """
    @spec actor(module(), atom(), struct()) :: {term(), term()}
    def actor(product, :anonymous, tenant), do: {nil, scope(product, tenant, nil)}

    def actor(product, :other_tenant, _tenant),
      do: actor(product, :member, tenant(product))

    def actor(product, :member, tenant), do: own_actor(product, product.member(), tenant)
    def actor(product, kind, tenant), do: own_actor(product, kind, tenant)

    defp own_actor(product, kind, tenant) do
      actor = call(product, :actor, [kind, tenant], "actor kind #{inspect(kind)}")
      {actor, scope(product, tenant, actor)}
    end

    @doc "The scope `actor` acts in within `tenant`."
    @spec scope(module(), struct(), term()) :: term()
    def scope(product, tenant, actor) do
      if exports?(product, :scope, 2),
        do: product.scope(tenant, actor),
        else: %Lagrange.Scope{tenant: tenant, actor: actor}
    end

    @doc "The reference arguments `product` lists; none when it lists none."
    @spec references(module()) :: [{module(), atom(), atom(), module()}]
    def references(product),
      do: if(exports?(product, :references, 0), do: product.references(), else: [])

    @doc "Checks the test's sandbox out through `product`."
    @spec sandbox(module(), map()) :: term()
    def sandbox(product, tags),
      do: if(exports?(product, :sandbox, 1), do: product.sandbox(tags), else: :ok)

    @doc "The locales `product` ships, its source locale first; none when it names none."
    @spec locales(module()) :: [String.t()]
    def locales(product),
      do:
        if(exports?(product, :locales, 0) and exports?(product, :translate, 3),
          do: product.locales(),
          else: []
        )

    @doc "A stub tenant and actor of `kind`, or nil when `product` builds none."
    @spec stub(module(), atom()) :: {struct(), term()} | nil
    def stub(product, kind) do
      if exports?(product, :stub, 1),
        do: product.stub(if(kind == :member, do: product.member(), else: kind))
    end

    defp exports?(product, fun, arity),
      do: Code.ensure_loaded?(product) and function_exported?(product, fun, arity)

    defp call(product, fun, args, what) do
      apply(product, fun, args)
    rescue
      error ->
        reraise ArgumentError,
                [
                  message:
                    "#{inspect(product)}.#{fun}/#{length(args)} cannot build #{what}: " <>
                      Exception.message(error)
                ],
                __STACKTRACE__
    end
  end

  defmodule Lagrange.Examples.Product.Platform do
    @moduledoc """
    The platform's product module: tenants from `Generators.Tenancy`, actors
    from `Generators.Accounts` and operators (`verification/FR-1233/S2`).
    """
    @moduledoc tier: :internal
    @behaviour Lagrange.Examples.Product

    alias Lagrange.Platform.TestSupport.Generators.{Accounts, Tenancy}

    @compile {:no_warn_undefined,
              [
                Accounts,
                Tenancy,
                Lagrange.Engine.Test.Glue,
                Lagrange.Operators.Operator,
                Lagrange.Tenancy.Tenant
              ]}

    @impl true
    def tenant(_opts), do: Tenancy.active_tenant()

    @impl true
    def actor(:member, _tenant), do: Accounts.normal_actor()
    def actor(:platform_admin, _tenant), do: Accounts.platform_admin()
    def actor(:operator, _tenant), do: operator()

    @impl true
    def tenant_state(tenant, :active), do: tenant

    @impl true
    def actor_kinds, do: [:member, :platform_admin, :operator]

    @impl true
    def tenant_states, do: [:active]

    @impl true
    def member, do: :member

    @impl true
    def scope(tenant, actor) do
      {:ok, scope} = Lagrange.Scope.for_tenant(tenant, actor: actor)
      scope
    end

    @impl true
    def sandbox(tags), do: Lagrange.Engine.Test.Glue.impl().sandbox(tags)

    @impl true
    def stub(:member) do
      tenant = struct(Lagrange.Tenancy.Tenant, id: Ash.UUID.generate(), state: :active)
      {tenant, Accounts.normal_actor()}
    end

    def stub(_kind), do: nil

    defp operator do
      operator =
        {Lagrange.Operators.Operator, %{disabled_at: nil}}
        |> Ash.Generator.seed_generator()
        |> Ash.Generator.generate()

      Ash.get!(Lagrange.Operators.Operator, operator.id, authorize?: false)
    end
  end
end
