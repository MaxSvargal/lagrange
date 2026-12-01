if Mix.env() == :test do
  defmodule Lagrange.Resource.Test.Isolation do
    @moduledoc """
    The tenant isolation test kit (`platform/FR-005` to `platform/FR-007`).

    The umbrella supplies the glue under `config :lagrange_resource,
    :test_isolation`: a module implementing this behaviour.

        use Lagrange.Resource.Test.Isolation, domain: MyApp.Catalog

    defines one test per case of the domain that no exception names, inside a
    module that already `use`s a case template with a database sandbox. A
    resource whose `tenant_isolation` section declares `isolated?(false)` or
    `isolated?(:by_check)` is excepted with that section's reason
    (`testing/FR-1467`).
    """
    @moduledoc tier: :extension

    alias Lagrange.Resource.TenantIsolation

    @kinds [:read, :update, :destroy]
    @tenant_attributes [:tenant_id, :tenant_ref]
    @max_parent_depth 8
    @optional_parent_depth 3

    @type kind :: :read | :update | :destroy
    @type isolation_case :: {Ash.Resource.t(), kind()}
    @type tenants :: {Lagrange.Scope.t(), Lagrange.Scope.t()}
    @type exception :: {Ash.Resource.t() | isolation_case(), String.t()}

    @doc "A scope for a fresh active tenant."
    @callback scope() :: Lagrange.Scope.t()

    @doc "Every exception the platform makes, each with its reason."
    @callback exceptions() :: [exception()]

    defmacro __using__(opts) do
      quote bind_quoted: [opts: opts] do
        domain = Keyword.fetch!(opts, :domain)

        for {resource, kind} = isolation_case <-
              Lagrange.Resource.Test.Isolation.generated_cases(domain, opts[:except]) do
          @tag isolation: isolation_case
          test "#{inspect(resource)} #{kind} stays within its tenant" do
            assert Lagrange.Resource.Test.Isolation.check(
                     unquote(Macro.escape(isolation_case)),
                     Lagrange.Resource.Test.Isolation.two_tenants(),
                     []
                   ) == :isolated
          end
        end
      end
    end

    @spec cases(Ash.Domain.t()) :: [isolation_case()]
    def cases(domain) do
      for resource <- Ash.Domain.Info.resources(domain),
          match?({:recognised, _}, TenantIsolation.classify(resource)),
          kind <- @kinds,
          Ash.Resource.Info.primary_action(resource, kind),
          do: {resource, kind}
    end

    @doc "The cases of `domain` no exception names; `except` defaults to the platform's."
    @spec generated_cases(Ash.Domain.t(), [exception()] | nil) :: [isolation_case()]
    def generated_cases(domain, except \\ nil) do
      excepted = excepted([domain], except || platform_exceptions())

      Enum.reject(cases(domain), fn {resource, _} = isolation_case ->
        Map.has_key?(excepted, resource) or Map.has_key?(excepted, isolation_case)
      end)
    end

    @doc "The tenant-scoped resources of `domains` that have no case and no exception."
    @spec uncovered([Ash.Domain.t()], [exception()]) :: [Ash.Resource.t()]
    def uncovered(domains, except) do
      excepted = excepted(domains, except)
      cased = domains |> Enum.flat_map(&cases/1) |> MapSet.new(&elem(&1, 0))

      for domain <- domains,
          resource <- Ash.Domain.Info.resources(domain),
          tenant_scoped?(resource),
          not MapSet.member?(cased, resource),
          not Map.has_key?(excepted, resource),
          uniq: true,
          do: resource
    end

    defp excepted(domains, except) do
      declared =
        for domain <- domains,
            resource <- Ash.Domain.Info.resources(domain),
            Lagrange.Resource.Info.tenant_isolation_isolated?(resource) in [false, :by_check],
            {:ok, reason} <- [Lagrange.Resource.Info.tenant_isolation_reason(resource)],
            do: {resource, reason}

      except |> validate!() |> Map.new() |> Map.merge(Map.new(declared))
    end

    @spec platform_exceptions() :: [exception()]
    def platform_exceptions, do: glue().exceptions()

    @spec two_tenants() :: tenants()
    def two_tenants do
      first = glue().scope()
      second = glue().scope()

      if first.tenant.id == second.tenant.id do
        raise ArgumentError, "the glue's scope/0 returned the same tenant twice"
      end

      {first, second}
    end

    @doc """
    Seeds a row for each tenant and, under the first tenant's scope, reaches for
    the second's: `:isolated` when it was not returned, changed or removed.

    A row whose parent is of the actor's kind belongs to that tenant's actor, so
    a read limited to the actor's own rows still finds the first tenant's.

    Raises when the check would prove nothing: a row the generator cannot seed,
    or a first tenant that cannot read its own row.
    """
    @spec check(isolation_case(), tenants(), keyword()) :: :isolated | {:leaked, String.t()}
    def check({resource, kind}, {first, second}, opts) do
      authorize? = Keyword.get(opts, :authorize?, true)
      first = as_owner(resource, first)
      second = as_owner(resource, second)
      own = seed(resource, first, @max_parent_depth)
      other = seed(resource, second, @max_parent_depth)

      if not visible?(resource, own, first, authorize?) do
        raise ArgumentError,
              "#{inspect(resource)}: the first tenant cannot read its own seeded row, " <>
                "so a missing row proves nothing"
      end

      reach(kind, resource, other, first, second, authorize?)
    end

    defp reach(:read, resource, other, first, _second, authorize?) do
      if visible?(resource, other, first, authorize?),
        do: {:leaked, "#{inspect(resource)}: the first tenant read the second's row"},
        else: :isolated
    end

    defp reach(:update, resource, other, first, second, authorize?) do
      action = Ash.Resource.Info.primary_action!(resource, :update)

      result =
        other
        |> Ash.Changeset.for_update(action.name, %{}, scope: first, authorize?: authorize?)
        |> Ash.update(scope: first, authorize?: authorize?)

      cond do
        stored(resource, other, second) != values(resource, other) ->
          {:leaked, "#{inspect(resource)}: the first tenant changed the second's row"}

        match?({:ok, _}, result) ->
          {:leaked,
           "#{inspect(resource)}: the first tenant's update of the second's row succeeded"}

        true ->
          :isolated
      end
    end

    defp reach(:destroy, resource, other, first, second, authorize?) do
      action = Ash.Resource.Info.primary_action!(resource, :destroy)
      result = Ash.destroy(other, action: action.name, scope: first, authorize?: authorize?)

      cond do
        stored(resource, other, second) == nil ->
          {:leaked, "#{inspect(resource)}: the first tenant destroyed the second's row"}

        result == :ok ->
          {:leaked,
           "#{inspect(resource)}: the first tenant's destroy of the second's row succeeded"}

        true ->
          :isolated
      end
    end

    defp visible?(resource, row, scope, authorize?) do
      action = Ash.Resource.Info.primary_action!(resource, :read)

      resource
      |> Ash.Query.for_read(action.name, %{}, scope: scope, authorize?: authorize?)
      |> Ash.Query.do_filter(primary_key(resource, row))
      |> Ash.read(scope: scope, authorize?: authorize?)
      |> case do
        {:ok, rows} -> rows != []
        {:error, %Ash.Error.Forbidden{}} -> false
        {:error, error} -> raise error
      end
    end

    defp stored(resource, row, owner) do
      resource
      |> Ash.Query.do_filter(primary_key(resource, row))
      |> Ash.read_one!(scope: owner, authorize?: false)
      |> case do
        nil -> nil
        found -> values(resource, found)
      end
    end

    defp values(resource, row),
      do: Map.take(row, resource |> Ash.Resource.Info.attribute_names() |> Enum.to_list())

    defp primary_key(resource, row) do
      resource |> Ash.Resource.Info.primary_key() |> Enum.map(&{&1, Map.fetch!(row, &1)})
    end

    defp seed(resource, _scope, 0) do
      raise ArgumentError, "#{inspect(resource)}: its required parents nest too deep to seed"
    end

    defp seed(resource, %{tenant: tenant} = scope, depth) do
      overrides =
        resource
        |> blank_optionals()
        |> Map.merge(patterned_strings(resource))
        |> Map.merge(random_binaries(resource))
        |> Map.merge(least_integers(resource))
        |> Map.merge(tenant_columns(resource, tenant))
        |> Map.merge(parents(resource, scope, depth))
        |> Lagrange.Examples.Generator.unset(resource)

      generator_opts =
        if Ash.Resource.Info.multitenancy_strategy(resource),
          do: [tenant: tenant],
          else: []

      {resource, overrides}
      |> Ash.Generator.seed_generator(generator_opts)
      |> Ash.Generator.generate()
    end

    defp blank_optionals(resource) do
      for attribute <- Ash.Resource.Info.attributes(resource),
          attribute.writable? or not attribute.generated?,
          attribute.allow_nil? or not is_nil(attribute.default),
          into: %{},
          do: {attribute.name, default(attribute.default)}
    end

    defp patterned_strings(resource) do
      for %{allow_nil?: false, default: nil} = attribute <- Ash.Resource.Info.attributes(resource),
          %Regex{} = pattern <- [regex(attribute.constraints[:match])],
          value = Enum.find(candidates(), &Regex.match?(pattern, &1)),
          into: %{},
          do: {attribute.name, value}
    end

    defp least_integers(resource) do
      for %{allow_nil?: false, default: nil, type: Ash.Type.Integer} = attribute <-
            Ash.Resource.Info.attributes(resource),
          into: %{},
          do: {attribute.name, attribute.constraints[:min] || 0}
    end

    defp random_binaries(resource) do
      for %{allow_nil?: false, default: nil, type: Ash.Type.Binary} = attribute <-
            Ash.Resource.Info.attributes(resource),
          into: %{},
          do: {attribute.name, :crypto.strong_rand_bytes(32)}
    end

    defp regex({module, function, args}), do: apply(module, function, args)
    defp regex(pattern), do: pattern

    defp candidates do
      hex = 32 |> :crypto.strong_rand_bytes() |> Base.encode16(case: :lower)
      short = binary_part(hex, 0, 12)
      [hex, "k" <> short, "K_" <> String.upcase(short), "k-" <> short]
    end

    defp default(fun) when is_function(fun, 0), do: fun.()
    defp default({module, function, args}), do: apply(module, function, args)
    defp default(value), do: value

    defp tenant_columns(resource, tenant) do
      Map.new(@tenant_attributes ++ actor_columns(resource), &{&1, tenant.id})
      |> Map.filter(fn {name, _} -> Ash.Resource.Info.attribute(resource, name) end)
    end

    defp as_owner(resource, scope) do
      case actor_columns(resource) do
        [] ->
          scope

        columns ->
          actor = Enum.reduce(columns, scope.actor || %{}, &Map.put(&2, &1, scope.tenant.id))
          %{scope | actor: actor}
      end
    end

    defp actor_columns(resource) do
      for policy <- Ash.Policy.Info.policies(resource),
          %{check_module: module} <- policy.policies || [],
          Code.ensure_loaded?(module),
          function_exported?(module, :isolates_on, 0),
          column = module.isolates_on(),
          Ash.Resource.Info.attribute(resource, column),
          uniq: true,
          do: column
    end

    defp parents(resource, scope, depth) do
      for %{type: :belongs_to} = relationship <- Ash.Resource.Info.relationships(resource),
          value = parent(resource, relationship, scope, depth),
          into: %{},
          do: {relationship.source_attribute, value}
    end

    defp parent(resource, relationship, %{tenant: tenant, actor: actor} = scope, depth) do
      attribute = Ash.Resource.Info.attribute(resource, relationship.source_attribute)

      cond do
        relationship.destination == tenant.__struct__ ->
          Map.fetch!(tenant, relationship.destination_attribute)

        is_struct(actor, relationship.destination) ->
          Map.fetch!(actor, relationship.destination_attribute)

        attribute.allow_nil? and depth <= @optional_parent_depth ->
          nil

        true ->
          relationship.destination
          |> seed(scope, depth - 1)
          |> Map.fetch!(relationship.destination_attribute)
      end
    end

    defp tenant_scoped?(resource) do
      case TenantIsolation.classify(resource) do
        {kind, _} when kind in [:recognised, :other_spelling] -> true
        _ -> Lagrange.Resource.Info.tenant_isolation_isolated?(resource) in [true, :by_check]
      end
    end

    defp validate!(except) do
      Enum.map(except, fn
        {key, reason} when is_binary(reason) ->
          if String.trim(reason) == "", do: no_reason!(key), else: {key, reason}

        {key, _} ->
          no_reason!(key)
      end)
    end

    defp no_reason!(key) do
      raise ArgumentError, "#{inspect(key)} is excepted from tenant isolation without a reason"
    end

    defp glue, do: Lagrange.Config.fetch_env!(:lagrange_resource, :test_isolation)
  end
end
