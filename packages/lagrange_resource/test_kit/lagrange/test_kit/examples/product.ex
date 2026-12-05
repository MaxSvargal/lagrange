if Mix.env() == :test do
  defmodule Lagrange.Examples.Product do
    @moduledoc """
    The tenants and actors a product's derived examples run with
    (`verification/FR-1233`). A product names its module once, `config
    :lagrange_resource, examples_product: Mod`, or per suite with `product:`.
    With neither, the module `:lagrange_kernel` names under `examples_product`
    serves: the platform's accounts.

    `tenant/1` builds a fresh tenant, `actor/2` an actor of a kind in a tenant
    and `tenant_state/2` puts a tenant into a named state. `member/0` names
    the kind a base example runs as; `actor_kinds/0` and `tenant_states/0`
    list the matrix's columns. A tenant is a map or struct with an `id`.
    `scope/2` returns what an action takes as `scope:` (default a
    `Lagrange.Scope`), `sandbox/1` checks the database out for a test, and
    `probe_tenant/0` returns an unsaved tenant the compile-time probe of a
    member's refusal may use.

    `references/0` lists the arguments that name a row of a tenant
    resource, as `{resource, action, argument, destination}` when the argument
    holds the destination's primary key, or with a fifth element, the
    destination attribute it holds instead, for the
    `another_tenant_reference` examples (`verification/FR-1588`); an argument a
    change turns into a relation is not visible to `Ash.Resource.Info`.
    `filter_arguments/0` lists, as `{resource, action, argument}`, the read
    arguments a preparation reads through `Ash.Query.get_argument/2`, for the
    `without_argument` examples (`verification/FR-1589`).

    `seeds/0` lists the resources whose rows `seed(resource, attributes,
    tenant)` builds, for a row the kit cannot draw column by column, as one
    under a database check across columns (`verification/FR-9112`). The seed
    keeps every attribute it is given.

    `crosses_tenants/0` names the actor kinds the product's policies let act
    in any tenant. The `another_tenant` example runs as the member of
    another tenant unless the member is named there, else as the first other
    kind that is not; with every kind named, no such example is derived and
    the summary says why (`verification/FR-9117`).
    """
    @moduledoc tier: :extension

    @callback tenant(opts :: keyword()) :: term()
    @callback actor(kind :: atom(), tenant :: term()) :: term()
    @callback tenant_state(tenant :: term(), state :: atom()) :: term()
    @callback actor_kinds() :: [atom()]
    @callback tenant_states() :: [atom()]
    @callback member() :: atom()
    @callback scope(tenant :: term(), actor :: term()) :: term()
    @callback sandbox(tags :: map()) :: term()
    @callback probe_tenant() :: term()
    @callback references() :: [
                {module(), atom(), atom(), module()}
                | {module(), atom(), atom(), module(), atom()}
              ]
    @callback filter_arguments() :: [{module(), atom(), atom()}]
    @callback seeds() :: [module()]
    @callback seed(resource :: module(), attributes :: map(), tenant :: term()) :: struct()
    @callback crosses_tenants() :: [atom()]

    @optional_callbacks scope: 2,
                        sandbox: 1,
                        probe_tenant: 0,
                        references: 0,
                        filter_arguments: 0,
                        seeds: 0,
                        seed: 3,
                        crosses_tenants: 0

    @doc "The product module: `product` when given, else the configured one."
    @spec impl(module() | nil) :: module()
    def impl(product \\ nil)
    def impl(nil), do: configured() || raise(ArgumentError, missing())
    def impl(product) when is_atom(product), do: product

    @doc """
    Checks, when a suite compiles, `product` or else the configured module:
    it is loaded, declares `@behaviour Lagrange.Examples.Product` and exports
    each required callback. Raises `CompileError` naming the module and what
    it misses (`verification/FR-9114`); no module at all passes, as `impl/1`
    names that at run time.
    """
    @spec check!(module() | nil) :: :ok
    def check!(product) do
      case product || configured() do
        nil -> :ok
        module -> check_module!(module)
      end
    end

    defp check_module!(module) do
      with {:module, ^module} <- Code.ensure_compiled(module),
           true <- __MODULE__ in behaviours(module),
           [] <- missing_callbacks(module) do
        :ok
      else
        {:error, reason} ->
          raise CompileError,
            description:
              "examples product #{inspect(module)} cannot be loaded (#{inspect(reason)})"

        false ->
          raise CompileError,
            description:
              "examples product #{inspect(module)} declares no " <>
                "`@behaviour Lagrange.Examples.Product`"

        missing ->
          raise CompileError,
            description:
              "examples product #{inspect(module)} misses the required callbacks " <>
                Enum.map_join(missing, ", ", fn {name, arity} -> "#{name}/#{arity}" end)
      end
    end

    defp behaviours(module) do
      module.module_info(:attributes) |> Keyword.get_values(:behaviour) |> List.flatten()
    end

    defp missing_callbacks(module) do
      required =
        __MODULE__.behaviour_info(:callbacks) -- __MODULE__.behaviour_info(:optional_callbacks)

      Enum.reject(required, fn {name, arity} -> function_exported?(module, name, arity) end)
    end

    @doc false
    @spec configured() :: module() | nil
    def configured do
      Lagrange.Config.get_env(:lagrange_resource, :examples_product) ||
        Lagrange.Config.get_env(:lagrange_kernel, :examples_product)
    end

    @doc """
    The actor of `kind` in `tenant`: `:anonymous` is nil, `:member` is the
    product's member kind. Raises naming the kind and the callback when the
    product cannot build it (`verification/FR-1233/S3`).
    """
    @spec actor!(module(), atom(), term()) :: term()
    def actor!(_product, :anonymous, _tenant), do: nil
    def actor!(product, :member, tenant), do: build(product, product.member(), tenant)
    def actor!(product, kind, tenant), do: build(product, kind, tenant)

    @doc """
    The actor of exactly `kind` in `tenant`, a kind of `actor_kinds/0` taken
    as itself: a kind named `:member` is that kind, not the member kind.
    """
    @spec kind_actor!(module(), atom(), term()) :: term()
    def kind_actor!(product, kind, tenant), do: build(product, kind, tenant)

    defp build(product, kind, tenant) do
      product.actor(kind, tenant)
    rescue
      error ->
        reraise ArgumentError,
                [
                  message:
                    "#{inspect(product)}.actor/2 cannot build actor kind #{inspect(kind)}: " <>
                      Exception.message(error)
                ],
                __STACKTRACE__
    end

    @doc "`tenant` put into `state` by the product, naming the callback when it cannot."
    @spec tenant_state!(module(), term(), atom()) :: term()
    def tenant_state!(product, tenant, state) do
      product.tenant_state(tenant, state)
    rescue
      error ->
        reraise ArgumentError,
                [
                  message:
                    "#{inspect(product)}.tenant_state/2 cannot put a tenant into #{inspect(state)}: " <>
                      Exception.message(error)
                ],
                __STACKTRACE__
    end

    @doc "What the product lists under the optional `callback`, none when it lists nothing."
    @spec listed(
            module() | nil,
            :references | :filter_arguments | :seeds | :crosses_tenants
          ) :: [term()]
    def listed(product, callback) do
      product = product || configured()

      if product && Code.ensure_loaded?(product) && function_exported?(product, callback, 0),
        do: apply(product, callback, []),
        else: []
    end

    @doc """
    The actor kind the `another_tenant` example runs as: the member kind
    unless `crosses_tenants/0` names it, else the first kind of
    `actor_kinds/0` neither named there nor `:anonymous`; nil when every
    kind crosses (`verification/FR-9117`).
    """
    @spec bound_kind(module() | nil) :: atom() | nil
    def bound_kind(product) do
      product = impl(product)
      crossing = listed(product, :crosses_tenants)

      if product.member() in crossing,
        do: Enum.find(product.actor_kinds(), &(&1 != :anonymous and &1 not in crossing)),
        else: product.member()
    end

    @doc "What an action of `actor` in `tenant` takes as `scope:`."
    @spec scope(module(), term(), term()) :: term()
    def scope(product, tenant, actor) do
      if function_exported?(product, :scope, 2),
        do: product.scope(tenant, actor),
        else: %Lagrange.Scope{tenant: tenant, actor: actor}
    end

    @doc "Checks the test's database out through the product, or the flow engine's glue."
    @spec sandbox(module() | nil, map()) :: term()
    def sandbox(product, tags) do
      product = product || configured()

      cond do
        product && Code.ensure_loaded?(product) && function_exported?(product, :sandbox, 1) ->
          product.sandbox(tags)

        flows = Lagrange.Examples.Flows.impl() ->
          flows.sandbox(tags)

        true ->
          :ok
      end
    end

    defp missing do
      "no examples product: set `config :lagrange_resource, examples_product: Mod`, " <>
        "a module of `@behaviour Lagrange.Examples.Product`, or pass `product:` to the suite"
    end
  end
end
