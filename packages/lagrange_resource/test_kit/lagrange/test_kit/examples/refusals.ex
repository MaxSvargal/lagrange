if Mix.env() == :test do
  defmodule Lagrange.Examples.Refusals do
    @moduledoc """
    Examples derived from an action's constraints and identities
    (`verification/FR-1235`), for a domain suite with `derive:` naming
    `:constraints`, `:identities` or `:read_back`:

    - `field/constraint`: the base input with one value that breaks one
      declared constraint (`allow_nil? false`, `max_length`, `min_length`,
      `match`, `one_of`, `min`, `max`) expects the action's invalid error on
      that field, its message in each locale the product ships, and no row
      changed. A constraint no value can break is named in the summary;
    - `identity/duplicate`: a create, then a second with the same identity
      values, expects the invalid error on the identity's keys and one row;
    - `read_back`: a create or update, then a fresh read by primary key,
      expects each accepted attribute equal to its cast input, except those
      the action sets itself, which the summary names.

    A product names its locales and catalog with the optional callbacks
    `locales/0` and `translate(msgid, vars, locale)`, nil for a missing
    message.
    """
    @moduledoc tier: :internal

    alias Lagrange.Examples.{Generated, Given, Info, Runner}

    @kinds [:constraints, :identities, :read_back]
    @strings [Ash.Type.String, Ash.Type.CiString]
    @numbers [Ash.Type.Integer, Ash.Type.Float, Ash.Type.Decimal]
    @not_one_of :lagrange_examples_not_one_of
    @misfits ["", " ", "!", "0", "a b", "zz-zz", "\n"]

    @doc false
    @spec kinds() :: [atom()]
    def kinds, do: @kinds

    @doc """
    The derived examples of `{resource, name}` for `kinds`, and the summary
    entries of what is not derived or not compared.
    """
    @spec derive({module(), atom()}, map(), [atom()]) :: {[map()], [{String.t(), String.t()}]}
    def derive({resource, name} = subject, base, kinds) do
      action = Ash.Resource.Info.action(resource, name)

      parts =
        for kind <- kinds, kind in @kinds do
          derive(kind, subject, action, base)
        end

      {Enum.flat_map(parts, &elem(&1, 0)), Enum.flat_map(parts, &elem(&1, 1))}
    end

    defp derive(:constraints, subject, %{type: type} = action, base)
         when type in [:create, :update] do
      results =
        for field <- fields(subject, action), {constraint, value} <- breaks(field, action) do
          case value do
            {:skip, why} ->
              {:skipped,
               {Info.key(subject, field.name), "#{constraint}: #{why}, so no refusal is derived"}}

            {:break, value} ->
              {:example,
               meta(base, :"#{field.name}/#{constraint}", {:invalid, field.name},
                 kind: {:constraint, field.name, constraint, value}
               )}
          end
        end

      {for({:example, meta} <- results, do: meta), for({:skipped, entry} <- results, do: entry)}
    end

    defp derive(:identities, {resource, _name}, %{type: :create}, base) do
      examples =
        for identity <- Ash.Resource.Info.identities(resource) do
          meta(base, :"#{identity.name}/duplicate", {:invalid, hd(identity.keys)},
            kind: {:duplicate, identity.name, identity.keys}
          )
        end

      {examples, []}
    end

    defp derive(:read_back, {resource, _name} = subject, %{type: type} = action, base)
         when type in [:create, :update] do
      set = set_by_action(action)
      accepted = Map.get(action, :accept) || []

      summary =
        if set != [] and Enum.any?(set, &(&1 in accepted)),
          do: [
            {Info.key(subject, :read_back), "not compared, set by the action: #{inspect(set)}"}
          ],
          else: []

      {[meta(base, :read_back, :ok, kind: {:read_back, accepted -- set})], summary}
      |> then(fn {examples, summary} ->
        if Ash.Resource.Info.primary_key(resource) == [],
          do: {[], summary},
          else: {examples, summary}
      end)
    end

    defp derive(_kind, _subject, _action, _base), do: {[], []}

    defp meta(base, name, outcome, kind: kind) do
      base
      |> Map.merge(%{
        name: name,
        outcome: outcome,
        setup?: false,
        derived: {base.name, :refusal},
        run: __MODULE__,
        refusal: kind
      })
      |> Map.delete(:key)
    end

    defp fields({resource, _name}, action) do
      accepted =
        for name <- Map.get(action, :accept) || [],
            attribute = Ash.Resource.Info.attribute(resource, name),
            do: required(attribute, action)

      accepted ++ Enum.filter(action.arguments, & &1.public?)
    end

    defp required(attribute, %{allow_nil_input: allow, require_attributes: require}) do
      cond do
        attribute.name in allow -> %{attribute | allow_nil?: true}
        attribute.name in require -> %{attribute | allow_nil?: false}
        true -> attribute
      end
    end

    defp required(attribute, _action), do: attribute

    @doc false
    @spec breaks(map(), map()) :: [{atom(), {:break, term()} | {:skip, String.t()}}]
    def breaks(field, _action) do
      type = Ash.Type.get_type(field.type)
      constraints = field.constraints || []

      required =
        if Map.get(field, :allow_nil?, true) == false, do: [{:required, {:break, nil}}], else: []

      required ++
        for {constraint, setting} <- constraints, breakable?(constraint, type) do
          {constraint, break(type, constraint, setting, constraints)}
        end
    end

    defp breakable?(constraint, type) do
      cond do
        type in @strings -> constraint in [:max_length, :min_length, :match]
        type in @numbers -> constraint in [:min, :max]
        type == Ash.Type.Atom -> constraint == :one_of
        type in [Ash.Type.Boolean, Ash.Type.UUID, Ash.Type.UUIDv7] -> false
        true -> constraint not in [:allow_empty?, :trim?, :precision, :scale, :storage_type]
      end
    end

    defp break(type, :max_length, max, _all) when type in @strings,
      do: {:break, String.duplicate("a", max + 1)}

    defp break(type, :min_length, min, all) when type in @strings and min > 1,
      do: check(type, String.duplicate("a", min - 1), all)

    defp break(_type, :min_length, _min, _all),
      do: {:skip, "an empty value is the required refusal"}

    defp break(type, :match, regex, all) when type in @strings do
      Enum.find_value(@misfits, {:skip, "every candidate value matches"}, fn candidate ->
        if not Regex.match?(regex, candidate) and String.trim(candidate) != "",
          do: check(type, candidate, all)
      end)
    end

    defp break(Ash.Type.Atom, :one_of, _list, _all), do: {:break, @not_one_of}

    defp break(Ash.Type.Decimal, :min, min, _all), do: {:break, Decimal.sub(Decimal.new(min), 1)}
    defp break(Ash.Type.Decimal, :max, max, _all), do: {:break, Decimal.add(Decimal.new(max), 1)}
    defp break(_type, :min, min, _all) when is_number(min), do: {:break, min - 1}
    defp break(_type, :max, max, _all) when is_number(max), do: {:break, max + 1}

    defp break(_type, constraint, _setting, _all),
      do: {:skip, "the generator cannot invert #{inspect(constraint)}"}

    defp check(type, value, constraints) do
      with {:ok, cast} <- Ash.Type.cast_input(type, value, constraints),
           false <- is_nil(cast),
           {:error, _} <- Ash.Type.apply_constraints(type, cast, constraints) do
        {:break, value}
      else
        _ -> {:skip, "#{inspect(value)} is not refused by the type"}
      end
    end

    defp set_by_action(action) do
      for %{change: {module, opts}} <- action.changes,
          module in [Ash.Resource.Change.SetAttribute, Ash.Resource.Change.Atomic],
          attribute = opts[:attribute],
          uniq: true,
          do: attribute
    end

    @doc "Runs derived refusal `name` of `companion` after its generated base."
    @spec run(module(), atom(), map()) :: :ok
    def run(companion, name, _context) do
      example = Info.example(companion, name)
      {resource, action} = Info.subject(companion)
      built = Given.build(companion, :generated)
      base = Given.resolve(Generated.values(resource, action), [:input], built)
      check!(example.refusal, example, resource, action, base, built, companion)
    end

    defp check!(
           {:constraint, field, _constraint, value},
           example,
           resource,
           action,
           base,
           built,
           companion
         ) do
      input = Map.put(Map.new(base.input), field, value)
      before = rows(resource, built)
      result = Runner.raw(resource, action, %{example | values: %{input: input}}, built)
      outcome = Runner.classify(result, example.key)
      after_rows = rows(resource, built)

      cond do
        outcome != {:invalid, field} ->
          fail(example, "expected the invalid error on #{inspect(field)}, got #{show(result)}")

        after_rows != before ->
          fail(
            example,
            "refused, yet #{inspect(resource)}'s rows changed: #{inspect(after_rows -- before)}"
          )

        true ->
          messages!(example, result, field, Info.product(companion))
      end
    end

    defp check!({:duplicate, identity, keys}, example, resource, action, base, built, _companion) do
      first = Runner.raw(resource, action, %{example | values: base, on: nil}, built)

      unless match?({:ok, _}, first),
        do: fail(example, "the first create did not pass: #{show(first)}")

      input = Map.new(base.input)
      drawn = Generated.input(resource, action)
      referenced = for {key, value} <- input, Map.get(drawn, key) != value, do: key
      fresh = resource |> Generated.input(action, 1) |> Map.drop(referenced)
      input = input |> Map.merge(fresh) |> Map.merge(Map.take(input, keys))
      second = Runner.raw(resource, action, %{example | values: %{input: input}, on: nil}, built)
      outcome = Runner.classify(second, example.key)

      same =
        Enum.count(rows(resource, built), &(Map.take(&1, keys) == Map.take(elem(first, 1), keys)))

      cond do
        not identity_refusal?(outcome, keys) ->
          fail(
            example,
            "identity #{inspect(identity)}: expected the invalid error on #{inspect(keys)}, " <>
              "got #{show(second)}; #{same} rows hold its values"
          )

        same != 1 ->
          fail(example, "identity #{inspect(identity)}: #{same} rows hold its values")

        true ->
          :ok
      end
    end

    defp check!({:read_back, compared}, example, resource, action, base, built, _companion) do
      on = if Ash.Resource.Info.action(resource, action).type == :update, do: :row
      result = Runner.raw(resource, action, %{example | values: base, on: on}, built)

      with {:ok, record} <- result,
           {:ok, stored} <- reread(resource, record, built) do
        mismatches =
          for field <- compared,
              Map.has_key?(Map.new(base.input), field),
              attribute = Ash.Resource.Info.attribute(resource, field),
              input = Map.new(base.input)[field],
              {:ok, cast} = Ash.Type.cast_input(attribute.type, input, attribute.constraints),
              not Ash.Type.equal?(attribute.type, cast, Map.get(stored, field)),
              do:
                "#{inspect(field)}: input #{inspect(input)}, read #{inspect(Map.get(stored, field))}"

        if mismatches == [],
          do: :ok,
          else: fail(example, "the row read back differs: " <> Enum.join(mismatches, "; "))
      else
        other -> fail(example, "the write or the read back did not pass: #{show(other)}")
      end
    end

    defp identity_refusal?({:invalid, field}, keys), do: field in keys
    defp identity_refusal?(_outcome, _keys), do: false

    defp reread(resource, record, built) do
      keys = Map.take(record, Ash.Resource.Info.primary_key(resource))
      Ash.get(resource, keys, authorize?: false, scope: built.scope)
    end

    defp messages!(example, {:error, error}, field, product) do
      if function_exported?(product, :locales, 0) and function_exported?(product, :translate, 3) do
        {msgid, vars} = error |> Ash.Error.to_error_class() |> message(field)

        missing =
          for locale <- product.locales(),
              product.translate(msgid, vars, locale) in [nil, ""],
              do: locale

        if missing == [],
          do: :ok,
          else:
            fail(
              example,
              "#{inspect(field)}: no message in #{Enum.join(missing, ", ")} for msgid #{inspect(msgid)}"
            )
      else
        :ok
      end
    end

    defp message(%{errors: errors}, field) do
      error = Enum.find(errors, hd(errors), &(Map.get(&1, :field) == field))

      case error do
        %{message: message, vars: vars} when is_binary(message) -> {message, vars}
        %Ash.Error.Changes.Required{} -> {"is required", []}
        other -> {Exception.message(other), []}
      end
    end

    defp rows(resource, built) do
      resource
      |> Ash.read!(authorize?: false, scope: built.scope)
      |> Enum.map(&Map.drop(&1, [:__meta__, :__metadata__, :aggregates, :calculations]))
      |> Enum.sort_by(&inspect(Map.get(&1, :id)))
    end

    defp show({:ok, record}), do: "a written row #{inspect(record)}"
    defp show(other), do: inspect(other)

    defp fail(example, message),
      do: raise(ExUnit.AssertionError, message: "#{example.key}: #{message}")
  end
end
