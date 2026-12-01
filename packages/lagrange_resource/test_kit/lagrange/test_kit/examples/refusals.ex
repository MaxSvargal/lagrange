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
      values, expects the invalid error on the identity's keys and one row.
      A create that upserts on the identity gets `identity/upsert` instead:
      the second create returns the first row's primary key, one row holds
      the identity's values and each attribute outside `upsert_fields` keeps
      the first row's value. An identity with a key the action does not
      accept, or that the upsert answers, is named in the summary
      (`verification/FR-9111`);
    - `read_back`: a create or update, then a fresh read by primary key,
      expects each accepted attribute equal to its cast input, except those
      the action sets itself, which the summary names, and those a change
      of the action sets whatever the input, which the run prints as not
      decided; a change that drops the input or cuts it fails. It writes
      the gate's run count of draws (`Lagrange.Examples.Gate.runs/1`), each
      rolled back where the data layer has transactions, passes over a draw
      the action refuses as invalid and fails when no draw wrote a value it
      could compare; an action that accepts nothing it does not set, or a
      resource with no primary key, is named in the summary as not decided.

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

    # The constraints of Ash's own types that cast, trim, shape or store a
    # value and refuse none (`verification/FR-9115`).
    @shapes [
      :allow_empty?,
      :trim?,
      :precision,
      :scale,
      :storage_type,
      :cast_dates_as,
      :timezone,
      :storage,
      :remove_nil_items?,
      :empty_values,
      :unsafe_to_atom?
    ]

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

    defp derive(:identities, {resource, _name} = subject, %{type: :create} = action, base) do
      identities = Ash.Resource.Info.identities(resource)
      upsert = upsert_identity(identities, action)
      tenant = Given.tenant_keys(resource)
      settable = (Map.get(action, :accept) || []) ++ tenant

      results =
        for identity <- identities do
          identity_example(identity, upsert, settable, tenant, subject, action, base)
        end

      {for({:example, meta} <- results, do: meta), for({:skipped, entry} <- results, do: entry)}
    end

    defp derive(:read_back, {resource, _name} = subject, %{type: type} = action, base)
         when type in [:create, :update] do
      set = set_by_action(action)
      accepted = Map.get(action, :accept) || []
      compared = accepted -- set
      key = Info.key(subject, :read_back)

      summary =
        if set != [] and Enum.any?(set, &(&1 in accepted)),
          do: [{key, "not compared, set by the action: #{inspect(set)}"}],
          else: []

      cond do
        Ash.Resource.Info.primary_key(resource) == [] ->
          {[],
           [
             {key, "not decided: #{inspect(resource)} has no primary key to read the row back by"}
           ]}

        compared == [] ->
          {[],
           [
             {key,
              "not decided: #{inspect(action.name)} accepts no attribute it does not set " <>
                "(#{inspect(set)})"}
           ]}

        true ->
          {[meta(base, :read_back, :ok, kind: {:read_back, compared})], summary}
      end
    end

    defp derive(_kind, _subject, _action, _base), do: {[], []}

    defp upsert_identity(identities, action) do
      if Map.get(action, :upsert?) && action.upsert_identity,
        do: Enum.find(identities, &(&1.name == action.upsert_identity))
    end

    # `verification/FR-9111`: the duplicate follows the action, never a key
    # written past it.
    defp identity_example(identity, upsert, settable, tenant, subject, action, base) do
      unset = identity.keys -- settable

      cond do
        unset != [] ->
          {:skipped,
           {Info.key(subject, identity.name),
            "identity #{inspect(identity.name)}: #{inspect(action.name)} does not accept " <>
              "#{Enum.map_join(unset, ", ", &inspect/1)}, so no duplicate is derived"}}

        upsert && upsert.name == identity.name ->
          {:example,
           meta(base, :"#{identity.name}/upsert", :ok,
             kind: {:upsert, identity.name, identity.keys, kept(elem(subject, 0), action)}
           )}

        upsert && upsert.keys -- (identity.keys ++ tenant) == [] ->
          {:skipped,
           {Info.key(subject, identity.name),
            "identity #{inspect(identity.name)} is answered by the upsert on " <>
              "#{inspect(upsert.name)}, so no duplicate is derived"}}

        true ->
          {:example,
           meta(base, :"#{identity.name}/duplicate", {:invalid, hd(identity.keys)},
             kind: {:duplicate, identity.name, identity.keys}
           )}
      end
    end

    # The attributes an upsert must leave as the first row had them: every
    # stored attribute outside `upsert_fields`, those an update default sets
    # and, with no `upsert_fields`, those the action accepts or sets itself.
    defp kept(resource, action) do
      attributes = Ash.Resource.Info.attributes(resource)
      touched = for %{update_default: default, name: name} <- attributes, default != nil, do: name

      replaced =
        case Ash.Changeset.expand_upsert_fields(action.upsert_fields, resource) do
          nil -> (Map.get(action, :accept) || []) ++ set_by_action(action)
          fields -> fields
        end

      for %{name: name} <- attributes, name not in (replaced ++ touched), do: name
    end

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
        constraint in @shapes -> false
        true -> true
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
      {first, second} = twice(example, resource, action, base, built, keys)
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

    defp check!(
           {:upsert, identity, keys, kept},
           example,
           resource,
           action,
           base,
           built,
           _companion
         ) do
      {{:ok, first}, second} = twice(example, resource, action, base, built, keys)
      primary_key = Ash.Resource.Info.primary_key(resource)
      first_key = Map.take(first, primary_key)
      rows = rows(resource, built)
      same = Enum.count(rows, &(Map.take(&1, keys) == Map.take(first, keys)))

      with {:ok, record} <- second,
           ^first_key <- Map.take(record, primary_key) do
        stored = Enum.find(rows, &(Map.take(&1, primary_key) == first_key)) || %{}

        changed =
          for field <- kept, Map.get(stored, field) != Map.get(first, field) do
            "#{inspect(field)}: #{inspect(Map.get(first, field))} became " <>
              inspect(Map.get(stored, field))
          end

        cond do
          same != 1 ->
            fail(example, "identity #{inspect(identity)}: #{same} rows hold its values")

          changed != [] ->
            fail(
              example,
              "identity #{inspect(identity)}: the upsert changed what it does not replace: " <>
                Enum.join(changed, "; ")
            )

          true ->
            :ok
        end
      else
        {:error, _error} ->
          fail(example, "identity #{inspect(identity)}: the upsert did not pass: #{show(second)}")

        other_key ->
          fail(
            example,
            "identity #{inspect(identity)}: the upsert wrote a second row #{inspect(other_key)}, " <>
              "not the first row #{inspect(first_key)}; #{same} rows hold its values"
          )
      end
    end

    # One write and read-back per draw of the gate's run count, each rolled
    # back where the data layer has transactions, so an update's draw meets
    # the row as built; a draw the action refuses as invalid is passed over.
    # A field a change of the action sets apart from the input (`apart?/3`)
    # is not compared and is printed as not decided; a run that compared no
    # written value and set none apart fails.
    defp check!({:read_back, compared}, example, resource, action, _base, built, _companion) do
      runs = Lagrange.Examples.Gate.runs()
      draws = Generated.draws(resource, action, runs)
      others = for field <- compared, into: %{}, do: {field, others(draws, field)}

      {count, by_change} =
        Enum.reduce(draws, {0, MapSet.new()}, fn drawn, {count, by_change} ->
          values = Given.resolve(Generated.values(resource, action, drawn), [:input], built)
          write = {resource, action, built, others}

          {compared_now, set} =
            rolled_back(resource, fn -> read_back!(compared, example, write, values) end)

          {count + compared_now, MapSet.union(by_change, set)}
        end)

      if MapSet.size(by_change) > 0,
        do:
          IO.puts(
            "#{example.key}: not decided, a change of the action sets " <>
              "#{inspect(Enum.sort(by_change))} whatever the input"
          )

      if count == 0 and MapSet.size(by_change) == 0,
        do:
          fail(
            example,
            "compared nothing in #{runs} draws: no draw wrote a value of #{inspect(compared)}"
          ),
        else: :ok
    end

    # A few distinct drawn values of `field`, for `apart?/3` to try instead of an input's.
    defp others(draws, field) do
      draws
      |> Enum.map(&Map.get(&1, field))
      |> Enum.reject(&is_nil/1)
      |> Enum.uniq()
      |> Enum.take(5)
    end

    defp read_back!(compared, example, {resource, action, built, _others} = write, values) do
      input = Map.new(values.input)
      changeset = changeset(resource, action, input, built)

      expected =
        for field <- compared,
            Map.get(input, field) != nil,
            attribute = Ash.Resource.Info.attribute(resource, field),
            cast = stored_form(attribute, input[field]),
            cast != nil,
            do: {attribute, cast}

      {by_change, pairs} = Enum.split_with(expected, &apart?(changeset, &1, {write, input}))

      with {:ok, record} <- write(changeset),
           {:ok, stored} <- reread(resource, record, built) do
        mismatches =
          for {%{name: field, type: type}, cast} <- pairs,
              # A generator, not a filter: a nil read is a mismatch to name.
              read <- [Map.get(stored, field)],
              not Ash.Type.equal?(type, cast, read),
              do: "#{inspect(field)}: input #{inspect(input[field])}, read #{inspect(read)}"

        if mismatches != [],
          do: fail(example, "the row read back differs: " <> Enum.join(mismatches, "; "))

        {length(pairs), MapSet.new(by_change, &elem(&1, 0).name)}
      else
        {:error, _error} = refused ->
          case Runner.classify(refused, example.key) do
            {:invalid, _field} -> {0, MapSet.new()}
            _other -> fail(example, "the write or the read back did not pass: #{show(refused)}")
          end

        other ->
          fail(example, "the write or the read back did not pass: #{show(other)}")
      end
    end

    # `fun`'s writes undone once it returns, where the data layer has transactions: an update
    # writes only the columns its changeset changes against the row as built, so a draw on a
    # row an earlier draw changed would read that draw's value back.
    defp rolled_back(resource, fun) do
      if Ash.DataLayer.data_layer_can?(resource, :transact) do
        {:error, {__MODULE__, result}} =
          Ash.DataLayer.transaction(resource, fn ->
            Ash.DataLayer.rollback(resource, {__MODULE__, fun.()})
          end)

        result
      else
        fun.()
      end
    end

    # The write as the action builds it, its changes run, before it is submitted; an update's
    # on the row as built.
    defp changeset(resource, action, input, built) do
      opts = [scope: built.scope]

      case Ash.Resource.Info.action(resource, action) do
        %{type: :update} -> Ash.Changeset.for_update(built.row, action, input, opts)
        _create -> Ash.Changeset.for_create(resource, action, input, opts)
      end
    rescue
      error -> {:error, error}
    end

    defp write({:error, _error} = refused), do: refused

    defp write(%Ash.Changeset{action_type: :update} = changeset) do
      Ash.update(changeset)
    rescue
      error -> {:error, error}
    end

    defp write(changeset) do
      Ash.create(changeset)
    rescue
      error -> {:error, error}
    end

    # A change of the action sets the attribute apart from the input when the changeset holds a
    # value other than the cast input, nil, the attribute's default or the row's value before
    # the write, and holds that same value for another input of the field. A change that drops
    # the input or derives the value from it, cutting or rounding it, is compared and fails.
    defp apart?(%Ash.Changeset{valid?: true} = changeset, {attribute, cast}, {write, input}) do
      %{name: field, type: type} = attribute
      held = Ash.Changeset.get_attribute(changeset, field)
      before = if changeset.action_type == :update, do: Map.get(changeset.data, field)
      default = if is_function(attribute.default), do: nil, else: attribute.default

      cond do
        Keyword.has_key?(changeset.atomics, field) -> false
        Enum.any?([cast, before, default], &Ash.Type.equal?(type, &1, held)) -> false
        held == nil -> false
        true -> held_for_another?(attribute, cast, held, {write, input})
      end
    end

    defp apart?(_changeset, _expected, _write), do: false

    defp held_for_another?(attribute, cast, held, {{resource, action, built, others}, input}) do
      other =
        Enum.find(others[attribute.name], fn value ->
          other = stored_form(attribute, value)
          other != nil and not Ash.Type.equal?(attribute.type, other, cast)
        end)

      case other && changeset(resource, action, Map.put(input, attribute.name, other), built) do
        %Ash.Changeset{valid?: true} = again ->
          Ash.Type.equal?(
            attribute.type,
            held,
            Ash.Changeset.get_attribute(again, attribute.name)
          )

        _none ->
          false
      end
    end

    # The value an input becomes once cast and constrained, as the write stores
    # it: an empty string a string attribute keeps as nil is nil, and compares nothing.
    defp stored_form(%{type: type, constraints: constraints}, value) do
      with {:ok, cast} <- Ash.Type.cast_input(type, value, constraints),
           {:ok, constrained} <- Ash.Type.apply_constraints(type, cast, constraints) do
        constrained
      else
        _error -> nil
      end
    end

    # A create, then a second with the same `keys` values and fresh others.
    defp twice(example, resource, action, base, built, keys) do
      first = Runner.raw(resource, action, %{example | values: base, on: nil}, built)

      unless match?({:ok, _}, first),
        do: fail(example, "the first create did not pass: #{show(first)}")

      input = Map.new(base.input)
      drawn = Generated.input(resource, action)
      referenced = for {key, value} <- input, Map.get(drawn, key) != value, do: key
      fresh = resource |> Generated.input(action, 1) |> Map.drop(referenced)
      input = input |> Map.merge(fresh) |> Map.merge(Map.take(input, keys))
      second = Runner.raw(resource, action, %{example | values: %{input: input}, on: nil}, built)
      {first, second}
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
