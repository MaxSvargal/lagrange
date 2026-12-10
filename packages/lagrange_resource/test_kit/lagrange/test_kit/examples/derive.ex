if Mix.env() == :test do
  defmodule Lagrange.Examples.Derive do
    @moduledoc """
    Examples derived from an action's declarations, each from the companion's
    first `:ok` example or, with none written, a generated base
    (`verification/FR-059`): another tenant's row, a missing row (answered as
    another tenant's on an isolated resource, so it leaks no existence), each row or
    input a `forbid_if` policy names, and each state the action may not
    start from (`verification/FR-013`, `verification/FR-014`).
    """
    @moduledoc tier: :internal

    alias Lagrange.Examples.{Draw, Generated, Given}
    alias Lagrange.Resource.Verification
    alias Ash.Resource.Validation.{AttributeDoesNotEqual, AttributeEquals, AttributeIn}

    @doc false
    @spec examples({module(), atom()} | module(), [map()], [{atom(), Macro.t()}], Macro.Env.t()) ::
            [map()]
    def examples({resource, name}, examples, values, env) do
      with true <- Ash.Resource.Info.resource?(resource),
           true <- Verification.Info.verified?(resource),
           %{} = action <- Ash.Resource.Info.action(resource, name),
           %{} = base <- base(examples, action) do
        given = values |> Keyword.fetch!(base.name) |> given(env)

        resource
        |> derive(action, base, given, product(env))
        |> Enum.reject(fn derived -> Enum.any?(examples, &(&1.name == derived.name)) end)
      else
        _ -> []
      end
    end

    def examples(_subject, _examples, _values, _env), do: []

    @doc false
    @spec generated({module(), atom()}, module() | nil) ::
            {:ok, map(), [map()]} | {:unbuildable, String.t()} | {:skipped, String.t()}
    def generated({resource, name}, product \\ nil) do
      with {:ok, base, given} <- Generated.base(resource, name, product) do
        action = Ash.Resource.Info.action(resource, name)
        {:ok, base, derive(resource, action, base, given, product)}
      end
    end

    defp derive(resource, action, base, given, product) do
      tenant(resource, action, base, product) ++
        missing(resource, action, base) ++
        forbidden(resource, action, base, given) ++
        transitions(resource, action, base, given)
    end

    @doc false
    @spec values(module(), map()) :: map()
    def values(companion, %{derived: {base, change}, on: on}) do
      values = companion |> base_values(base) |> Map.delete(:expect)
      values |> apply_change(change, on, companion) |> apart(change, on, companion)
    end

    # `verification/FR-1403`: the example's rows hold identity values of their
    # own, so an identity checked eagerly refuses neither the base nor the
    # example. A string identity attribute a row names becomes `:unique`
    # (`Given.seed/4` makes it so), unless the change sets it on that row.
    defp apart(%{given: given} = values, change, on, companion) when is_list(given) do
      default =
        case Lagrange.Examples.Info.subject(companion) do
          {module, _action} -> module
          module -> module
        end

      values
      |> Map.put(:given, Enum.map(given, &apart_row(&1, change, on, default)))
      |> apart_input(default, change)
    end

    defp apart(values, _change, _on, _companion), do: values

    # The base's own action leaves its identity values in its rows, so the
    # example's input takes values of its own as well.
    defp apart_input(%{input: input} = values, resource, change) when is_map(input) do
      kept = with {:input, attribute, _value} <- change, do: attribute
      kept = if is_atom(kept), do: kept

      if Ash.Resource.Info.resource?(resource),
        do: %{
          values
          | input:
              Enum.reduce(
                identity_names(resource),
                input,
                &unique(&1, &2, resource, kept, :input)
              )
        },
        else: values
    end

    defp apart_input(values, _default, _change), do: values

    defp apart_row({_name, {:version, _of}} = version, _change, _on, _default), do: version

    defp apart_row({name, entry}, change, on, default) do
      {resource, attributes} = Given.record(entry, default)
      kept = if name == on, do: kept(change), else: nil

      {name,
       {resource,
        Enum.reduce(identity_names(resource), attributes, &unique(&1, &2, resource, kept, :row))}}
    end

    defp fresh(_name, :row), do: :unique

    defp fresh(name, :input), do: Lagrange.Examples.Given.unique(name)

    defp kept({:record, attribute, _value}), do: attribute
    defp kept(_change), do: nil

    defp identity_names(resource),
      do: resource |> Ash.Resource.Info.identities() |> Enum.flat_map(& &1.keys) |> Enum.uniq()

    defp unique(name, attributes, resource, kept, target) do
      attribute = Ash.Resource.Info.attribute(resource, name)

      if name != kept and is_binary(Map.get(attributes, name)) and attribute != nil and
           attribute.type in [Ash.Type.String, Ash.Type.CiString] and
           not Keyword.has_key?(attribute.constraints || [], :match),
         do: Map.put(attributes, name, fresh(name, target)),
         else: attributes
    end

    defp base_values(companion, base), do: Draw.sample(companion.__lagrange_example__(base))

    defp apply_change(values, {:actor, :read}, _on, _companion), do: Map.put(values, :expect, [])
    defp apply_change(values, {:actor, _type}, _on, _companion), do: values
    defp apply_change(values, :missing, _on, _companion), do: Map.put(values, :missing, true)
    defp apply_change(values, :refusal, _on, _companion), do: values

    defp apply_change(values, {:input, attribute, value}, _on, _companion) do
      Map.update(values, :input, %{attribute => value}, &Map.put(Map.new(&1), attribute, value))
    end

    defp apply_change(values, {:record, attribute, value}, on, companion) do
      {resource, _action} = Lagrange.Examples.Info.subject(companion)

      given =
        Enum.map(values[:given] || [], fn
          {^on, entry} ->
            {resource, attributes} = Given.record(entry, resource)
            {on, {resource, Map.put(attributes, attribute, value)}}

          other ->
            other
        end)

      Map.put(values, :given, given)
    end

    defp base(examples, %{type: type}) do
      Enum.find(examples, fn example ->
        example.outcome == :ok and not example.setup? and not Map.has_key?(example, :derived) and
          example.actor == :member and (type not in [:update, :destroy] or example.on != nil)
      end)
    end

    defp given(values_ast, env) do
      case values_ast do
        {:%{}, _, fields} ->
          case Keyword.fetch(fields, :given) do
            {:ok, ast} -> Lagrange.Examples.Literal.value(ast, env)
            :error -> []
          end
      end
    rescue
      _ -> []
    end

    defp tenant(resource, %{type: type}, base, product)
         when type in [:create, :update, :destroy, :read] do
      if isolated?(resource) and bound?(product) do
        outcome = if type == :read, do: :ok, else: refusal(resource, type)
        kind = if type == :read, do: :read, else: type
        [derived(base, :another_tenant, outcome, {:actor, kind}, actor: :other_tenant)]
      else
        []
      end
    end

    defp tenant(_resource, _action, _base, _product), do: []

    @doc """
    The summary entry of `subject`'s `another_tenant` example when no actor
    kind is bound to a tenant (`verification/FR-9117`), none otherwise.
    """
    @spec unbound({module(), atom()}, module() | nil) :: [{String.t(), String.t()}]
    def unbound({resource, name} = subject, product) do
      %{type: type} = Ash.Resource.Info.action(resource, name)

      if type in [:create, :update, :destroy, :read] and isolated?(resource) and
           not bound?(product),
         do: [
           {Lagrange.Examples.Info.key(subject, :another_tenant),
            "every actor kind crosses tenants (`crosses_tenants/0`), so no another_tenant " <>
              "example is derived"}
         ],
         else: []
    end

    # With no product module to read, every kind is taken as bound, as before
    # `crosses_tenants/0`.
    defp bound?(product) do
      case product || Lagrange.Examples.Product.configured() do
        nil -> true
        product -> Lagrange.Examples.Product.bound_kind(product) != nil
      end
    end

    defp product(env) do
      if Module.open?(env.module),
        do: Module.get_attribute(env.module, :lagrange_examples_product)
    end

    defp missing(resource, %{type: type}, base) when type in [:update, :destroy] do
      outcome = refusal(resource, :update)
      [derived(base, :missing_row, outcome, :missing)]
    end

    defp missing(_resource, _action, _base), do: []

    defp refusal(_resource, :create), do: :forbidden

    defp refusal(resource, _type) do
      cond do
        not isolated?(resource) -> :not_found
        is_nil(Ash.Resource.Info.multitenancy_strategy(resource)) -> :forbidden
        true -> :refused
      end
    end

    defp isolated?(resource) do
      Lagrange.Resource in Spark.extensions(resource) and
        Lagrange.Resource.Info.tenant_isolation_isolated?(resource) == true
    end

    defp forbidden(resource, action, base, given) do
      row = row(resource, base, given)

      for policy <- Ash.Policy.Info.policies(resource),
          applies?(policy, action),
          %{type: :forbid_if} = check <- policy.policies,
          {target, attribute, value} <- forbid(check, action.type),
          target == :input or (row != nil and Map.get(row, attribute) != value) do
        name = :"#{attribute}_#{value}"

        case target do
          :record ->
            outcome = guard(action, Map.put(row, attribute, value)) || :forbidden
            derived(base, name, outcome, {:record, attribute, value})

          :input ->
            derived(base, name, :forbidden, {:input, attribute, value})
        end
      end
    end

    defp transitions(resource, %{type: type} = action, base, given)
         when type in [:update, :destroy] do
      row = row(resource, base, given)

      for {attribute, from} <- allowed(resource, action.name),
          row != nil,
          value <- states(resource, attribute),
          value not in from do
        row = Map.put(row, attribute, value)
        outcome = guard(action, row) || {:invalid, attribute}
        derived(base, :"from_#{value}", outcome, {:record, attribute, value})
      end
    end

    defp transitions(_resource, _action, _base, _given), do: []

    @doc false
    @spec allowed(module(), atom()) :: [{atom(), [atom()]}]
    def allowed(resource, action) do
      declared =
        for %{action: ^action, attribute: attribute, from: from} <-
              Verification.Info.transitions(resource),
            do: {attribute, from}

      machine =
        if AshStateMachine in Spark.extensions(resource) do
          attribute = AshStateMachine.Info.state_machine_state_attribute!(resource)

          from =
            for %{action: ^action, from: from} <-
                  AshStateMachine.Info.state_machine_transitions(resource),
                state <- List.wrap(from),
                do: state

          if from == [], do: [], else: [{attribute, Enum.uniq(from)}]
        else
          []
        end

      Enum.uniq_by(declared ++ machine, &elem(&1, 0))
    end

    defp states(resource, attribute) do
      resource
      |> Ash.Resource.Info.attribute(attribute)
      |> Map.get(:constraints, [])
      |> Keyword.get(:one_of, [])
    end

    @doc false
    @spec expected(module(), atom(), map() | {:gone, map()}) :: term()
    def expected(resource, name, {:gone, row}) do
      case expected(resource, name, row) do
        :ok -> refusal(resource, :update)
        refused -> refused
      end
    end

    def expected(resource, name, row) do
      action = Ash.Resource.Info.action(resource, name)

      refusal =
        Enum.find_value(allowed(resource, name), fn {attribute, from} ->
          if Map.get(row, attribute) not in from, do: {:invalid, attribute}
        end)

      forbidden =
        Enum.any?(Ash.Policy.Info.policies(resource), fn policy ->
          applies?(policy, action) and
            Enum.any?(policy.policies, fn
              %{type: :forbid_if} = check ->
                Enum.any?(forbid(check, action.type), fn
                  {:record, attribute, value} -> Map.get(row, attribute) == value
                  _input -> false
                end)

              _check ->
                false
            end)
        end)

      guard(action, row) || refusal || if(forbidden, do: :forbidden, else: :ok)
    end

    @doc false
    @spec next(module(), atom(), map()) :: map() | {:gone, map()}
    def next(resource, name, row) do
      case Ash.Resource.Info.action(resource, name) do
        %{type: :destroy} ->
          {:gone, row}

        _action ->
          target =
            if AshStateMachine in Spark.extensions(resource) do
              attribute = AshStateMachine.Info.state_machine_state_attribute!(resource)

              Enum.find_value(AshStateMachine.Info.state_machine_transitions(resource), fn
                %{action: ^name, to: to} -> {attribute, List.first(List.wrap(to))}
                _transition -> nil
              end)
            end

          case target do
            {attribute, to} -> Map.put(row, attribute, to)
            nil -> row
          end
      end
    end

    defp row(resource, base, given) do
      case base.on && List.keyfind(given, base.on, 0) do
        {_on, entry} ->
          {_resource, attributes} = Given.record(entry, resource)
          attributes

        _ ->
          nil
      end
    rescue
      ArgumentError -> nil
    end

    defp guard(action, row) do
      Enum.find_value(action.changes, fn
        %Ash.Resource.Validation{validation: {module, opts}} -> refused(module, opts, row)
        _change -> nil
      end)
    end

    defp refused(AttributeEquals, opts, row),
      do: unless(Map.get(row, opts[:attribute]) == opts[:value], do: {:invalid, opts[:attribute]})

    defp refused(AttributeDoesNotEqual, opts, row),
      do: if(Map.get(row, opts[:attribute]) == opts[:value], do: {:invalid, opts[:attribute]})

    defp refused(AttributeIn, opts, row),
      do: unless(Map.get(row, opts[:attribute]) in opts[:list], do: {:invalid, opts[:attribute]})

    defp refused(_module, _opts, _row), do: nil

    defp applies?(%{condition: conditions}, action) do
      Enum.all?(List.wrap(conditions), fn
        {Ash.Policy.Check.ActionType, opts} -> action.type in List.wrap(opts[:type])
        {Ash.Policy.Check.Action, opts} -> action.name in List.wrap(opts[:action])
        {Ash.Policy.Check.Static, opts} -> opts[:result] == true
        _other -> false
      end)
    end

    defp forbid(%{check_module: Ash.Policy.Check.Expression, check_opts: opts}, type)
         when type in [:update, :destroy] do
      case opts[:expr] do
        %Ash.Query.Call{name: :==, args: [%Ash.Query.Ref{attribute: attribute}, value]}
        when is_atom(attribute) and (is_atom(value) or is_binary(value) or is_number(value)) ->
          [{:record, attribute, value}]

        _ ->
          []
      end
    end

    defp forbid(%{check_module: Ash.Policy.Check.ChangingAttributes, check_opts: opts}, :create) do
      for {attribute, change} <- opts[:changing] || [],
          is_list(change),
          Keyword.has_key?(change, :to),
          do: {:input, attribute, change[:to]}
    end

    defp forbid(_check, _type), do: []

    defp derived(base, name, outcome, change, overrides \\ []) do
      base
      |> Map.merge(%{
        name: name,
        outcome: outcome,
        actor: Keyword.get(overrides, :actor, base.actor),
        setup?: false,
        derived: {base.name, change}
      })
      |> Map.drop([:key, :row])
    end
  end
end
