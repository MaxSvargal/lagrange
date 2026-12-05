if Mix.env() == :test do
  defmodule Lagrange.Examples.WithoutArgument do
    @moduledoc """
    The `without_argument` examples (`verification/FR-1589`), for a domain
    suite with `derive:` naming `:without_argument`: for each read of a
    tenant resource, one example named `without_argument/<argument>` per
    optional argument and per argument the product lists under
    `filter_arguments/0`. It seeds two rows of the tenant that the argument
    would tell apart (when the resource has an attribute of the argument's
    name) and one row of another tenant, then reads with the argument left
    out through `Ash.can?`, as an access matrix asks, and through a real call,
    each keeping the base's other required arguments. A required argument passes only on the invalid
    error naming it. An optional one passes only when the call succeeds and
    `Ash.can?` answers true. It fails when Ash warns about comparing a value
    with `nil`, when the read returns another tenant's row, or when it
    returns more of the tenant's rows than any one value of the argument
    selects.
    """
    @moduledoc tier: :internal

    import ExUnit.CaptureIO, only: [with_io: 2]
    import ExUnit.CaptureLog, only: [with_log: 1]

    alias Lagrange.Examples.{Generated, Given, Info, Product, Runner}

    @kind :without_argument
    @nil_warning "Comparing values with `nil`"

    @doc false
    @spec kind() :: atom()
    def kind, do: @kind

    @doc "The derived examples of `{resource, name}` when `kinds` names `:without_argument`."
    @spec derive({module(), atom()}, map(), [atom()], module() | nil) :: [map()]
    def derive({resource, name}, base, kinds, product) do
      action = Ash.Resource.Info.action(resource, name)

      if @kind in kinds and action.type == :read and tenant?(resource) do
        for {argument, required?} <- arguments(resource, action, product),
            do: meta(base, argument, required?)
      else
        []
      end
    end

    defp arguments(resource, action, product) do
      listed =
        for {^resource, name, argument} <- Product.listed(product, :filter_arguments),
            name == action.name,
            do: argument

      for argument <- action.arguments,
          optional?(argument) or argument.name in listed,
          do: {argument.name, not optional?(argument)}
    end

    defp optional?(argument), do: argument.allow_nil? or Map.get(argument, :default) != nil

    defp tenant?(resource) do
      Ash.Resource.Info.multitenancy_strategy(resource) != nil or
        Given.tenant_keys(resource) != []
    end

    defp meta(base, argument, required?) do
      base
      |> Map.merge(%{
        name: :"without_argument/#{argument}",
        outcome: :ok,
        setup?: false,
        derived: {base.name, :refusal},
        run: __MODULE__,
        refusal: {:without_argument, argument, required?}
      })
      |> Map.delete(:key)
    end

    @doc "Runs derived example `name` of `companion`."
    @spec run(module(), atom(), map()) :: :ok
    def run(companion, name, _context) do
      example = Info.example(companion, name)
      {:without_argument, argument, required?} = example.refusal
      {resource, action} = Info.subject(companion)
      product = Info.product(companion)
      built = Given.base(:member, product)
      attribute = Ash.Resource.Info.attribute(resource, argument)

      own = for value <- values(attribute, 2), do: seed(resource, attribute, value, built.tenant)
      other = seed(resource, attribute, List.first(values(attribute, 1)), product.tenant([]))
      input = others(resource, action, argument, built)

      {warnings, {allowed, result}} =
        with_warnings(fn ->
          {can?(resource, action, input, built), read(resource, action, input, built)}
        end)

      returned = if match?({:ok, rows} when is_list(rows), result), do: elem(result, 1)
      outcome = Runner.classify(result, Info.key({resource, action}, name))
      own_ids = MapSet.new(own, & &1.id)
      leaked = Enum.filter(List.wrap(returned), &(&1.id == other.id))
      kept = Enum.filter(List.wrap(returned), &MapSet.member?(own_ids, &1.id))

      cond do
        warnings =~ @nil_warning ->
          fail(
            example,
            argument,
            "Ash warned with the argument left out: #{String.trim(warnings)}"
          )

        required? and outcome != {:invalid, argument} ->
          fail(
            example,
            argument,
            "expected the invalid error on the left-out argument, got #{inspect(result)}"
          )

        not required? and not is_list(returned) ->
          fail(
            example,
            argument,
            "the read without the argument did not pass: #{inspect(result)}"
          )

        not required? and allowed != true ->
          fail(
            example,
            argument,
            "Ash.can? answers #{inspect(allowed)} for the read the call allows"
          )

        leaked != [] ->
          fail(example, argument, "returned another tenant's row: #{inspect(leaked)}")

        length(kept) > most_selected(own, attribute) ->
          fail(
            example,
            argument,
            "returned #{length(kept)} rows no single #{inspect(argument)} selects: " <>
              inspect(Enum.map(kept, &Map.take(&1, [:id, argument])))
          )

        true ->
          :ok
      end
    end

    defp with_warnings(fun) do
      {result, log} =
        with_log(fn ->
          with_io(:stderr, fun)
        end)

      {value, output} = result
      {output <> log, value}
    end

    # The base's other required arguments, so only `argument` is left out: a read that also
    # requires, say, `tenant_id` is not judged by the error on that one.
    defp others(resource, action, argument, built) do
      required =
        for %{name: name} = arg <- Ash.Resource.Info.action(resource, action).arguments,
            name != argument,
            not optional?(arg),
            do: name

      input = Given.resolve(Generated.values(resource, action), [:input], built).input

      for {name, value} <- input,
          name in required,
          not match?({:given, _, _}, value),
          into: %{},
          do: {name, value}
    rescue
      _error -> %{}
    end

    defp can?(resource, action, input, built) do
      Ash.can?({resource, action, input}, built.actor,
        scope: built.scope,
        maybe_is: true,
        return_forbidden_error?: false
      )
    rescue
      error -> {:raised, Exception.message(error)}
    end

    defp read(resource, action, input, built) do
      resource |> Ash.Query.for_read(action, input, scope: built.scope) |> Ash.read()
    rescue
      error -> {:error, error}
    end

    # The most rows of the tenant one value of the argument selects.
    defp most_selected(own, nil), do: length(own)

    defp most_selected(own, %{name: name}),
      do: own |> Enum.frequencies_by(&Map.get(&1, name)) |> Map.values() |> Enum.max(fn -> 0 end)

    # The same draw on every run, as `Lagrange.Examples.Generated.input/3` seeds its own.
    @doc false
    @spec values(map() | nil, non_neg_integer()) :: [term()]
    def values(nil, count), do: List.duplicate(nil, count)

    def values(%{type: type, constraints: constraints}, count) do
      generator = Lagrange.Examples.Generator.of(type, constraints)
      seed = :erlang.phash2({type, constraints})

      # A seeded stream keeps one small size, so each draw grows its own.
      for size <- 1..50 do
        generator |> StreamData.resize(size) |> StreamData.seeded(seed + size) |> Enum.at(0)
      end
      |> Enum.uniq()
      |> Enum.take(count)
    rescue
      _error -> List.duplicate(nil, count)
    end

    defp seed(resource, nil, _value, tenant), do: Given.seed(resource, %{}, tenant)

    defp seed(resource, %{name: name}, value, tenant),
      do: Given.seed(resource, %{name => value}, tenant)

    defp fail(example, argument, message),
      do:
        raise(ExUnit.AssertionError, message: "#{example.key}: #{inspect(argument)}: #{message}")
  end
end
