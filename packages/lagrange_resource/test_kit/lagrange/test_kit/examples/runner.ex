if Mix.env() == :test do
  defmodule Lagrange.Examples.Runner do
    @moduledoc """
    The body of an example's test: builds its state, pins the engine clock
    to `at`, runs the action as the example's actor or the step in a context
    of that scope, classifies the result and asserts the outcome and `expect`
    (`verification/FR-001`, `verification/FR-004`, `verification/FR-007`).
    A `steps` example drives its flow through `Lagrange.Engine.Test` and asserts
    the run's final state and the roles it ran (`verification/FR-035`).
    """
    @moduledoc tier: :internal

    alias Lagrange.Examples.{Constraints, Fakes, Given, Info, References, Step, Steps}
    alias Lagrange.Verification.Violated

    @compile {:no_warn_undefined, [Step, Steps, Lagrange.Engine.Clock.Fake]}

    @doc "Runs example `name` of `companion`."
    @spec run(module(), atom(), map()) :: :ok
    def run(companion, name, _context) do
      example = Info.example(companion, name)

      pin(example.values[:at])
      built = companion |> Given.build(name) |> escape(example.values[:setup])
      values = Given.resolve(example.values, [:input, :state, :expect, :fakes, :steps], built)
      example = %{example | values: values}
      Fakes.prepare(values[:fakes] || [])

      case Info.subject(companion) do
        {flow, _step} when is_map_key(values, :steps) ->
          Steps.run(flow, example, built)

        flow when is_atom(flow) ->
          Steps.run(flow, example, built)

        {module, declaration} = subject when is_map_key(example, :derived) ->
          cond do
            References.derived?(example) -> References.run(companion, subject, example, built)
            Constraints.derived?(example) -> Constraints.run(companion, subject, example, built)
            true -> assert_outcome!(example, run_subject(module, declaration, example, built))
          end

        {module, declaration} ->
          assert_outcome!(example, run_subject(module, declaration, example, built))
      end
    end

    defp run_subject(module, declaration, example, built) do
      if flow?(module),
        do: run_step(module, declaration, example, built),
        else: run_action(module, declaration, example, built)
    end

    defp pin(nil), do: :ok

    defp pin(%DateTime{} = at) do
      if not Code.ensure_loaded?(Lagrange.Engine.Clock.Fake),
        do:
          raise(
            ArgumentError,
            "an example's `at` pins the engine clock; add lagrange_engine in test"
          )

      Lagrange.Engine.Clock.Fake.bind(at)
    end

    @doc "Whether `module` is a flow; false without lagrange_engine."
    @spec flow?(module()) :: boolean()
    def flow?(module), do: Code.ensure_loaded?(Step) and Step.flow?(module)

    @doc false
    @spec action(module(), atom(), map(), map()) :: term()
    def action(resource, name, example, built), do: run_action(resource, name, example, built)

    defp run_action(resource, name, example, built) do
      action = Ash.Resource.Info.action(resource, name)
      classify(attempt(resource, action, example, built), example.key)
    end

    defp run_step(flow, name, example, built) do
      {:ok, step} = Step.fetch(flow, name)
      state = Step.state(example.values)
      compensate? = example.outcome == :compensated

      try do
        context = Step.context(step, built, example.values[:waited] || 0)
        Step.run(flow, step, state, context, compensate?)
      rescue
        violated in Violated -> reraise %{violated | example: example.key}, __STACKTRACE__
      end
    end

    @doc false
    @spec exercise(module(), map(), map()) :: term()
    def exercise(companion, input, built) do
      {module, declaration} = Info.subject(companion)
      key = Info.key({module, declaration}, :exercise)
      example = %{key: key, outcome: :ok, on: nil, values: %{input: input}}

      if flow?(module),
        do: run_step(module, declaration, example, built),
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

    @doc "Submits the example's call unclassified: `{:ok, value}`, `:ok` or `{:error, error}`."
    @spec call(module(), struct(), map(), map()) :: term()
    def call(resource, action, example, built), do: attempt(resource, action, example, built)

    defp invoke(resource, action, example, built) do
      case prepare(resource, action, example, built) do
        %Ash.Changeset{action_type: :create} = changeset -> Ash.create(changeset)
        %Ash.Changeset{action_type: :update} = changeset -> Ash.update(changeset)
        %Ash.Changeset{} = changeset -> Ash.destroy(changeset, return_destroyed?: true)
        %Ash.Query{} = query -> Ash.read(query)
        %Ash.ActionInput{} = input -> Ash.run_action(input)
      end
    end

    @doc "The changeset, query or action input example's call submits, unrun."
    @spec prepare(module(), struct(), map(), map()) ::
            Ash.Changeset.t() | Ash.Query.t() | Ash.ActionInput.t()
    def prepare(resource, %{type: type} = action, example, built) do
      opts = [scope: built.scope]
      input = Map.new(example.values[:input] || %{})

      case type do
        :create -> Ash.Changeset.for_create(resource, action.name, input, opts)
        :update -> Ash.Changeset.for_update(record(example, built), action.name, input, opts)
        :destroy -> Ash.Changeset.for_destroy(record(example, built), action.name, input, opts)
        :read -> Ash.Query.for_read(resource, action.name, input, opts)
        :action -> Ash.ActionInput.for_action(resource, action.name, input, opts)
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

    defp assert_outcome!(example, result) do
      expected = example.outcome
      actual = with {:ok, _value} <- result, do: :ok

      if not outcome?(expected, actual) do
        raise ExUnit.AssertionError,
          message:
            "#{example.key}: expected outcome #{inspect(expected)}, got #{inspect(result)}",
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
