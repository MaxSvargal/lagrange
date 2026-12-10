if Mix.env() == :test do
  defmodule Lagrange.Examples.Generated do
    @moduledoc """
    The base `:ok` example of an action no companion writes one for: inputs
    from `Ash.Generator`, the product's member of a fresh tenant as the
    actor (`verification/FR-1233`), the tenant's keys and required parents
    filled, and for an update, destroy or
    read a seeded row in a state the action may start from
    (`verification/FR-059`).

    An action whose policies refuse the member before any data is read is
    skipped only where the access matrix's file (`test/access.matrix`, or
    `access_matrix:` under `config :lagrange_resource, Lagrange.Examples`)
    pins the member's cells of the action as `refuse`. Otherwise the base
    runs, and a refusal fails it naming the policy.
    """
    @moduledoc tier: :internal

    alias Lagrange.Examples.{Derive, Generator, Given, Info, Matrix, Product}

    @types [:create, :update, :destroy, :read]
    @refused "a member is refused: `Ash.can?` answers false before any data is read"

    @doc false
    @spec base(module(), atom(), module() | nil) ::
            {:ok, map(), keyword()} | {:unbuildable, String.t()} | {:skipped, String.t()}
    def base(resource, name, product \\ nil) do
      action = Ash.Resource.Info.action(resource, name)

      cond do
        is_nil(action) ->
          {:unbuildable, "no action #{inspect(name)}"}

        action.type not in @types ->
          {:unbuildable, "a generic action states no tenant, policy or transition to derive"}

        reason = ungenerable(resource, action) ->
          {:unbuildable, reason}

        reason = unseedable(given(resource, action)) ->
          {:unbuildable, reason}

        reason = unchecked(given(resource, action), product) ->
          {:unbuildable, reason}

        not refused?(resource, action, product) ->
          built(resource, action)

        pinned?(resource, action, product) ->
          {:skipped, @refused <> ", as #{matrix_file()} pins"}

        # Unpinned, the refusal is named and the base still runs, failing with the policy's
        # report, not a green skip (finding 8 of the kit's verification).
        true ->
          {:ok, meta, given} = built(resource, action)

          reason =
            @refused <>
              ", and #{matrix_file()} pins no `refuse` for the member, so the base runs " <>
              "and fails naming the policy"

          {:ok, Map.put(meta, :refused, reason), given}
      end
    end

    defp built(resource, action) do
      given = given(resource, action)

      meta = %{
        name: :generated,
        line: 0,
        fields: [:given, :input],
        given: Keyword.keys(given),
        states: [],
        actor: :member,
        outcome: :ok,
        on: if(action.type in [:update, :destroy], do: :row),
        setup?: false,
        steps?: false,
        generated: true
      }

      {:ok, meta, given}
    end

    @doc """
    Fails example `name` of `companion` with the base's error when its
    generated base fails, before the example runs its own action
    (`verification/FR-9113`).
    """
    @spec ensure!(module(), atom(), map()) :: :ok
    def ensure!(companion, name, context) do
      case outcome(companion, context) do
        :ok ->
          :ok

        {:error, message} ->
          raise ExUnit.AssertionError,
            message:
              "#{Info.key(Info.subject(companion), name)}: " <>
                "#{Info.key(Info.subject(companion), :generated)} failed: #{message}. " <>
                "A written example (`verification/FR-001`) or `skip:` with a reason " <>
                "takes the action out"
      end
    end

    @doc """
    The outcome of `companion`'s generated base, `:ok` or `{:error, message}`,
    run once per run whichever test asks first: in a process of its own,
    inside a transaction rolled back after it where the data layer has one,
    keeping the outcome and never the row (`verification/FR-9113`).
    """
    @spec outcome(module(), map()) :: :ok | {:error, String.t()}
    def outcome(companion, context) do
      key = {__MODULE__, companion}

      case :persistent_term.get(key, nil) do
        nil ->
          outcome =
            fn ->
              seed!(companion)
              run_base(companion, context)
            end
            |> Task.async()
            |> Task.await(:infinity)

          :persistent_term.put(key, outcome)
          outcome

        outcome ->
          outcome
      end
    end

    @doc "Forgets `companion`'s base outcome, as a fresh run starts without it."
    @spec forget(module()) :: :ok
    def forget(companion) do
      :persistent_term.erase({__MODULE__, companion})
      :ok
    end

    # The base's process draws from the run's seed and the companion, as a test process draws from
    # the run's seed and the test's name, so its rows do not depend on which test asked first.
    defp seed!(companion) do
      seed = Keyword.get(ExUnit.configuration(), :seed) || 0
      :rand.seed(:exsss, {seed, :erlang.phash2(companion), 1})
    end

    defp run_base(companion, context) do
      {resource, _action} = Info.subject(companion)
      run = fn -> attempt(companion, context) end

      if Ash.DataLayer.data_layer_can?(resource, :transact) do
        case Ash.DataLayer.transaction(resource, fn ->
               Ash.DataLayer.rollback(resource, {:outcome, run.()})
             end) do
          {:error, {:outcome, outcome}} -> outcome
          {:error, error} -> {:error, Exception.format(:error, error)}
          {:ok, _never} -> {:error, "the base's transaction was not rolled back"}
        end
      else
        run.()
      end
    end

    defp attempt(companion, context) do
      :ok = Lagrange.Examples.Runner.run(companion, :generated, context)
    rescue
      error -> {:error, Exception.message(error)}
    catch
      kind, reason -> {:error, Exception.format(kind, reason)}
    end

    @doc false
    @spec values(module(), atom(), map() | nil) :: map()
    def values(resource, name, drawn \\ nil) do
      action = Ash.Resource.Info.action(resource, name)

      input =
        (drawn || input(resource, name))
        |> Map.drop(optional_references(resource, action))
        |> Map.merge(references(resource, action))

      %{given: given(resource, action), input: input}
    end

    @doc """
    `count` drawn inputs of `resource`'s action `name`: the base's input
    first, then one draw per size from 2 up, each seeded as the base is, so
    every run draws the same.
    """
    @spec draws(module(), atom(), pos_integer()) :: [map()]
    def draws(resource, name, count) do
      generator =
        Ash.Generator.action_input(
          resource,
          name,
          Generator.borrowed(
            resource,
            declared(resource, Ash.Resource.Info.action(resource, name))
          )
        )

      seed = :erlang.phash2({resource, name})

      more =
        for size <- 2..count//1 do
          generator
          |> StreamData.resize(size)
          |> StreamData.seeded(seed + size)
          |> Enum.at(0)
          |> Map.new()
        end

      [input(resource, name) | more]
    end

    @doc false
    @spec input(module(), atom(), non_neg_integer()) :: map()
    def input(resource, name, salt \\ 0) do
      borrowed =
        Generator.borrowed(resource, declared(resource, Ash.Resource.Info.action(resource, name)))

      resource
      |> Ash.Generator.action_input(name, borrowed)
      |> StreamData.seeded(:erlang.phash2({resource, name}) + salt)
      |> Enum.at(0)
      |> Map.new()
    end

    defp refused?(resource, action, product) do
      product = Product.impl(product)
      tenant = probe_tenant(product)
      actor = Product.actor!(product, :member, tenant)
      keys = Map.new(Given.tenant_keys(resource), &{&1, tenant.id})
      input = input(resource, action.name)

      filled =
        for {key, _} <- references(resource, action), into: input do
          {key, Map.get(keys, key, Ash.UUID.generate())}
        end

      subject =
        if action.type in [:update, :destroy],
          do: {struct(resource, keys), action.name, filled},
          else: {resource, action.name, filled}

      Ash.can?(subject, actor,
        scope: Product.scope(product, tenant, actor),
        run_queries?: false,
        maybe_is: :maybe,
        return_forbidden_error?: false
      ) == false
    rescue
      _ -> false
    catch
      :no_probe -> false
    end

    # The access matrix's file pins the refusal: it holds rows of the member kind for the
    # action, each `refuse`. A policy that starts refusing a member the rows allow, or that
    # no row decides, is no pin, so the base runs and fails naming the policy.
    defp pinned?(resource, action, product) do
      prefix =
        Enum.join([Info.key({resource, action.name}), Product.impl(product).member()], "\t") <>
          "\t"

      decisions =
        for row <- Matrix.read(matrix_file()),
            String.starts_with?(row.key, prefix),
            do: row.decision

      decisions != [] and Enum.all?(decisions, &(&1 == "refuse"))
    end

    defp matrix_file do
      :lagrange_resource
      |> Lagrange.Config.get_env(Lagrange.Examples, [])
      |> Keyword.get(:access_matrix, "test/access.matrix")
    end

    defp probe_tenant(product) do
      if function_exported?(product, :probe_tenant, 0),
        do: product.probe_tenant(),
        else: throw(:no_probe)
    end

    defp given(resource, action) do
      parents =
        for relationship <- parents(resource, action),
            do: {relationship.name, {relationship.destination, %{}}}

      row =
        if action.type == :create,
          do: [],
          else: [row: {resource, Map.new(Derive.allowed(resource, action.name), &start/1)}]

      version = if versions(resource, action), do: [version: {:version, :row}], else: []

      parents ++ row ++ version
    end

    defp start({attribute, [from | _]}), do: {attribute, from}

    defp references(resource, action) do
      fields = fields(resource, action)

      tenant =
        for key <- Given.tenant_keys(resource), key in fields, into: %{} do
          {key, {:given, :tenant, :id}}
        end

      parents =
        for relationship <- parents(resource, action), into: %{} do
          {relationship.source_attribute,
           {:given, relationship.name, relationship.destination_attribute}}
        end

      version =
        case versions(resource, action) do
          nil ->
            %{}

          relationship ->
            [key] = Ash.Resource.Info.primary_key(relationship.destination)
            %{version_id: {:given, :version, key}}
        end

      parents |> Map.merge(tenant) |> Map.merge(version)
    end

    # `verification/FR-9122`: a reference the action does not require stays unset.
    defp parents(resource, action) do
      required = required(resource, action)
      Enum.filter(belongs_to(resource, action), &(&1.source_attribute in required))
    end

    defp optional_references(resource, action) do
      required = required(resource, action)

      for relationship <- belongs_to(resource, action),
          relationship.source_attribute not in required,
          do: relationship.source_attribute
    end

    defp belongs_to(resource, action) do
      fields = fields(resource, action)
      tenant_keys = Given.tenant_keys(resource)

      resource
      |> Ash.Resource.Info.relationships()
      |> Enum.filter(fn relationship ->
        relationship.type == :belongs_to and relationship.source_attribute in fields and
          relationship.source_attribute not in tenant_keys
      end)
    end

    # The fields `action` cannot run without: an argument that allows no nil, an attribute it
    # requires, and on a create an attribute that allows no nil and has no default.
    defp required(resource, action) do
      require = Map.get(action, :require_attributes, [])
      allow = Map.get(action, :allow_nil_input, [])

      attributes =
        for name <- Map.get(action, :accept) || [],
            attribute = Ash.Resource.Info.attribute(resource, name),
            name in require or
              (action.type == :create and not attribute.allow_nil? and
                 is_nil(attribute.default) and name not in allow),
            do: name

      arguments = for argument <- action.arguments, not argument.allow_nil?, do: argument.name
      attributes ++ arguments
    end

    # `verification/FR-9121`: an update's `version_id` argument names a version of its row.
    defp versions(resource, %{type: :update, arguments: arguments}) do
      if Enum.any?(arguments, &(&1.name == :version_id)), do: Given.versions(resource)
    end

    defp versions(_resource, _action), do: nil

    defp fields(resource, action), do: Enum.map(declared(resource, action), & &1.name)

    # The accepted attributes and public arguments of `action`.
    defp declared(resource, action) do
      accepted =
        for name <- Map.get(action, :accept) || [],
            attribute = Ash.Resource.Info.attribute(resource, name),
            do: attribute

      accepted ++ Enum.filter(action.arguments, & &1.public?)
    end

    defp unseedable(given) do
      Enum.find_value(rows(given), fn resource ->
        keys = resource |> Ash.Resource.Info.identities() |> Enum.flat_map(& &1.keys)

        Enum.find_value(keys, fn key ->
          attribute = Ash.Resource.Info.attribute(resource, key)

          if attribute && Keyword.has_key?(attribute.constraints || [], :match),
            do:
              "seeding #{inspect(resource)}: identity #{inspect(key)} gets a unique string its `match:` pattern refuses"
        end)
      end)
    end

    # `verification/FR-9112`: a row under a database check no builder answers.
    defp unchecked(given, product) do
      given
      |> rows()
      |> needed(MapSet.new())
      |> Enum.find_value(fn resource ->
        case Given.unbuilt_checks(resource, product) do
          [] ->
            nil

          checks ->
            "seeding #{inspect(resource)}: no builder meets its check constraints " <>
              Enum.join(checks, ", ") <> "; list it under the product's `seeds/0`"
        end
      end)
    end

    defp rows(given), do: for({_name, {resource, %{}}} <- given, do: resource)

    # The resources seeding `resources` writes: each and its required parents.
    defp needed([], seen), do: MapSet.to_list(seen)

    defp needed([resource | rest], seen) do
      if MapSet.member?(seen, resource) do
        needed(rest, seen)
      else
        parents =
          for %{type: :belongs_to, allow_nil?: false} = relationship <-
                Ash.Resource.Info.relationships(resource),
              relationship.source_attribute not in Given.tenant_keys(resource),
              do: relationship.destination

        needed(parents ++ rest, MapSet.put(seen, resource))
      end
    end

    defp ungenerable(resource, action) do
      accepted =
        for name <- Map.get(action, :accept) || [],
            attribute = Ash.Resource.Info.attribute(resource, name),
            do: {"attribute", attribute}

      arguments = for argument <- action.arguments, argument.public?, do: {"argument", argument}

      Enum.find_value(accepted ++ arguments, fn {kind, field} ->
        try do
          Generator.of(field.type, field.constraints)

          if Keyword.has_key?(field.constraints || [], :match),
            do: "#{kind} #{inspect(field.name)}: the generator ignores its `match:` pattern"
        rescue
          _ -> "#{kind} #{inspect(field.name)}: #{inspect(field.type)} has no generator"
        end
      end)
    end
  end
end
