if Mix.env() == :test do
  defmodule Lagrange.Examples.Runner do
    @moduledoc """
    The body of an example's test: builds its state, pins the flow engine's
    clock to `at`, runs the action as the example's actor or the step in a context
    of that scope, classifies the result and asserts the outcome and `expect`
    (`verification/FR-001`, `verification/FR-004`, `verification/FR-007`).
    An example with a drawn field runs once per draw (`verification/FR-1246`).
    A `steps` example drives its flow through `Lagrange.Examples.Flows` and asserts
    the run's final state and the roles it ran (`verification/FR-035`).
    A derived `another_tenant` read also reads as the row's own member, which
    must find a seeded row, else the other tenant's empty read fails.
    """
    @moduledoc tier: :internal

    alias Lagrange.Examples.{Draw, Fakes, Flows, Given, Info}
    alias Lagrange.Verification.Violated

    @raw :lagrange_examples_raw_result

    @doc "Runs example `name` of `companion`."
    @spec run(module(), atom(), map()) :: :ok
    def run(companion, name, context) do
      example = Info.example(companion, name)
      Draw.run(example, context, &run_values(companion, %{example | values: &1}))
    end

    defp run_values(companion, example) do
      pin(example.values[:at])
      built = companion |> Given.build(example) |> escape(example.values[:setup])
      values = Given.resolve(example.values, [:input, :state, :expect, :fakes, :steps], built)
      example = %{example | values: values}
      Fakes.prepare(values[:fakes] || [])

      case Info.subject(companion) do
        {flow, _step} when is_map_key(values, :steps) ->
          Flows.impl!("a `steps` example").run_steps(flow, example, built)

        flow when is_atom(flow) ->
          Flows.impl!("a flow companion").run_steps(flow, example, built)

        {module, declaration} ->
          assert_outcome!(
            example,
            run_subject(module, declaration, example, built),
            Process.delete(@raw)
          )

          control!(example, {module, declaration}, built, Info.product(companion))
      end
    end

    # `another_tenant` of a read: the same read as the row's own member must
    # find a seeded row, else the other tenant's empty result proves nothing.
    defp control!(
           %{derived: {_base, {:actor, :read}}} = example,
           {resource, name},
           built,
           product
         ) do
      {actor, scope} = Given.actor(:member, built.tenant, product)
      seeded = for {_name, %^resource{} = row} <- built, do: key(resource, row)
      own = %{built | actor: actor, scope: scope}
      result = attempt(resource, Ash.Resource.Info.action(resource, name), example, own)

      read =
        case result do
          {:ok, rows} when is_list(rows) -> Enum.map(rows, &key(resource, &1))
          _other -> []
        end

      found = Enum.filter(seeded, &(&1 in read))

      cond do
        seeded == [] ->
          raise ExUnit.AssertionError,
            message:
              "#{example.key}: no row of #{inspect(resource)} is seeded in the row's own tenant, " <>
                "so the other tenant's empty read proves nothing"

        found == [] ->
          raise ExUnit.AssertionError,
            message:
              "#{example.key}: the same read as the row's own member found no seeded row " <>
                "(#{inspect(result)}), so the other tenant's empty read proves nothing"

        true ->
          :ok
      end
    end

    defp control!(_example, _subject, _built, _product), do: :ok

    defp key(resource, row), do: Map.take(row, Ash.Resource.Info.primary_key(resource))

    defp run_subject(module, declaration, example, built) do
      if Flows.flow?(module),
        do: Flows.impl().run_step(module, declaration, example, built),
        else: run_action(module, declaration, example, built)
    end

    defp pin(nil), do: :ok
    defp pin(%DateTime{} = at), do: Flows.impl!("an `at:` field").pin(at)

    @doc false
    @spec action(module(), atom(), map(), map()) :: term()
    def action(resource, name, example, built), do: run_action(resource, name, example, built)

    @doc false
    @spec raw(module(), atom(), map(), map()) :: term()
    def raw(resource, name, example, built),
      do: attempt(resource, Ash.Resource.Info.action(resource, name), example, built)

    defp run_action(resource, name, example, built) do
      action = Ash.Resource.Info.action(resource, name)
      raw = attempt(resource, action, example, built)
      Process.put(@raw, raw)
      classify(raw, example.key)
    end

    @doc false
    @spec exercise(module(), map(), map()) :: term()
    def exercise(companion, input, built) do
      {module, declaration} = Info.subject(companion)
      key = Info.key({module, declaration}, :exercise)
      example = %{key: key, outcome: :ok, on: nil, values: %{input: input}}

      if Flows.flow?(module),
        do: Flows.impl().run_step(module, declaration, example, built),
        else: run_action(module, declaration, example, built)
    end

    @doc false
    @spec classify(term(), String.t()) :: term()
    def classify({:ok, value}, _key), do: {:ok, value}
    def classify(:ok, _key), do: {:ok, nil}

    def classify({:error, error}, key) do
      error = Ash.Error.to_error_class(error)

      case violated(error) do
        %Violated{} = violated -> raise %{violated | example: key}
        nil -> outcome(error)
      end
    end

    defp escape(built, nil), do: built
    defp escape(built, {module, fun}), do: apply(module, fun, [built])

    defp attempt(resource, action, example, built) do
      invoke(resource, action, example, built)
    rescue
      error -> {:error, error}
    end

    defp invoke(resource, %{type: type} = action, example, built) do
      opts = [scope: built.scope]
      input = Map.new(example.values[:input] || %{})

      case type do
        :create ->
          resource |> Ash.Changeset.for_create(action.name, input, opts) |> Ash.create()

        :update ->
          record(example, built)
          |> Ash.Changeset.for_update(action.name, input, opts)
          |> Ash.update()

        :destroy ->
          record(example, built)
          |> Ash.Changeset.for_destroy(action.name, input, opts)
          |> Ash.destroy(return_destroyed?: true)

        :read ->
          resource |> Ash.Query.for_read(action.name, input, opts) |> Ash.read()

        :action ->
          resource |> Ash.ActionInput.for_action(action.name, input, opts) |> Ash.run_action()
      end
    end

    defp record(%{on: on, values: %{missing: true}}, built),
      do: %{Map.fetch!(built, on) | id: Ash.UUIDv7.generate()}

    defp record(%{on: on}, built), do: Map.fetch!(built, on)

    defp outcome(%Ash.Error.Forbidden{}), do: :forbidden

    defp outcome(%Ash.Error.Invalid{errors: errors} = error)
         when is_list(errors) and errors != [] do
      if Enum.any?(errors, &missing?/1), do: :not_found, else: invalid(error)
    end

    defp outcome(error), do: {:error, error}

    defp missing?(%Ash.Error.Changes.StaleRecord{}), do: true
    defp missing?(%Ash.Error.Query.NotFound{}), do: true
    defp missing?(_error), do: false

    defp invalid(%Ash.Error.Invalid{errors: [first | _]} = error) do
      case field(first, error) do
        nil -> {:error, error}
        field -> {:invalid, field}
      end
    end

    defp field(%{field: field}, _error) when is_atom(field) and not is_nil(field), do: field
    defp field(%{fields: [field | _]}, _error) when is_atom(field), do: field

    defp field(%AshStateMachine.Errors.NoMatchingTransition{}, %{changeset: %{resource: resource}}),
         do: AshStateMachine.Info.state_machine_state_attribute!(resource)

    defp field(_first, _error), do: nil

    defp violated(%Violated{} = violated), do: violated

    defp violated(%{errors: errors}) when is_list(errors),
      do: Enum.find_value(errors, &violated/1)

    defp violated(%{error: error}), do: violated(error)
    defp violated(_other), do: nil

    defp assert_outcome!(example, result, raw) do
      expected = example.outcome
      actual = with {:ok, _value} <- result, do: :ok

      if not outcome?(expected, actual) do
        raise ExUnit.AssertionError,
          message:
            "#{example.key}: expected outcome #{inspect(expected)}, got #{inspect(result)}" <>
              cause(raw),
          left: expected,
          right: actual
      end

      with {:ok, value} <- result,
           {:ok, expect} <- Map.fetch(example.values, :expect),
           false <- matches?(expect, value) do
        raise ExUnit.AssertionError,
          message: "#{example.key}: the result does not match expect",
          left: expect,
          right: value
      end

      :ok
    end

    # The errors behind a classified result, by module, so a failure names its cause.
    defp cause({:error, error}) do
      errors =
        case Ash.Error.to_error_class(error) do
          %{errors: [_ | _] = errors} -> errors
          error -> [error]
        end

      " from " <>
        Enum.map_join(errors, "; ", &"#{inspect(&1.__struct__)}: #{message(&1)}")
    end

    defp cause(_raw), do: ""

    # A policy refusal names the policies that decided it, whatever
    # `show_policy_breakdowns?` says.
    defp message(%Ash.Error.Forbidden.Policy{} = error),
      do: Ash.Error.Forbidden.Policy.report(error, help_text?: false)

    defp message(error), do: Exception.message(error)

    defp outcome?(:refused, actual), do: actual in [:forbidden, :not_found]
    defp outcome?(expected, actual), do: expected == actual

    @doc false
    @spec matches?(term(), term()) :: boolean()
    def matches?(expect, value) when is_map(expect) and not is_struct(expect) and is_map(value) do
      Enum.all?(expect, fn {key, want} ->
        Map.has_key?(value, key) and matches?(want, Map.get(value, key))
      end)
    end

    def matches?(expect, value) when is_list(expect) and is_list(value) do
      length(expect) == length(value) and
        expect |> Enum.zip(value) |> Enum.all?(fn {want, got} -> matches?(want, got) end)
    end

    def matches?(expect, value), do: expect == value
  end
end
