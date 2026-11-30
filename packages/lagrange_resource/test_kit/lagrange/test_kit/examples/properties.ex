if Mix.env() == :test do
  defmodule Lagrange.Examples.Properties do
    @moduledoc """
    A companion's properties (`verification/FR-008`, `verification/FR-016`,
    `verification/FR-019`): a generator filtered by the subject's `requires`,
    one run of the subject on a drawn input, the property each verified action
    derives from its declared outcomes and contract (`verification/FR-1248`: the
    draws its `requires` keeps, held to its `ensures` and to each invariant whose
    `after` names it), and a failure printed as a ready `example`.
    """
    @moduledoc tier: :internal

    alias Lagrange.Examples.{Flows, Generator, Given, Info, Runner}
    alias Lagrange.Resource.Invariants
    alias Lagrange.Resource.Verification
    alias Lagrange.Verification.Violated

    @doc false
    @spec inputs(module(), StreamData.t(term())) :: StreamData.t(term())
    def inputs(companion, generator) do
      {module, name} = Info.subject(companion)

      if Flows.flow?(module),
        do: Flows.impl().inputs(module, name, generator),
        else: generator
    end

    @doc false
    @spec exercise(module(), term()) :: term()
    def exercise(companion, input) do
      built =
        case Process.get({__MODULE__, companion}) do
          nil ->
            built = Given.base(:member, Info.product(companion))
            Process.put({__MODULE__, companion}, built)
            built

          built ->
            built
        end

      Runner.exercise(companion, input, built)
    end

    @doc false
    @spec derives?({module(), atom()} | module()) :: boolean()
    def derives?({resource, name}) do
      Ash.Resource.Info.resource?(resource) and Verification.Info.verified?(resource) and
        Ash.Resource.Info.action(resource, name) != nil and
        (Verification.Info.outcomes(resource, name) != nil or contract?(resource, name))
    end

    def derives?(_subject), do: false

    # Whether the action declares a `requires` or an `ensures`, or can break an invariant.
    defp contract?(resource, name) do
      Enum.any?(
        Verification.Info.requires(resource) ++ Verification.Info.ensures(resource),
        &(&1.action == name)
      ) or breakable(resource, name) != []
    end

    defp breakable(resource, name),
      do: Enum.filter(Invariants.Info.invariants(resource), &(name in &1.after))

    @doc "The actions of `resource` with a derived property."
    @spec derived(module()) :: [atom()]
    def derived(resource) do
      for action <- Ash.Resource.Info.actions(resource),
          derives?({resource, action.name}),
          do: action.name
    end

    @doc false
    @spec declared(module(), map()) :: :ok
    def declared(companion, context) do
      {resource, name} = Info.subject(companion)

      outcome(resource, name, context,
        product: Info.product(companion),
        literals: literals(companion)
      )
    end

    @doc """
    The property of `resource`'s verified action `name`: every drawn input its
    `requires` keeps ends in a declared outcome (`verification/FR-016`) and
    breaks no `ensures` and no invariant (`verification/FR-1248`). A draw whose
    row breaks an invariant beforehand proves nothing and is passed over; no
    draw kept fails.
    `product:` and `literals:` as for a companion.
    """
    @spec outcome(module(), atom(), map(), keyword()) :: :ok
    def outcome(resource, name, context, opts \\ []) do
      action = Ash.Resource.Info.action(resource, name)
      declared = Verification.Info.outcomes(resource, name)
      built = Given.base(:member, opts[:product])
      pinned = Given.references(resource, built.tenant)
      input = Generator.input(resource, name, pinned, Keyword.get(opts, :literals, %{}))

      draws =
        if action.type in [:update, :destroy],
          do: StreamData.fixed_map(%{row: Generator.row(resource, pinned), input: input}),
          else: StreamData.fixed_map(%{input: input})

      key = Info.key({resource, name}, :any_input)

      kept = :counters.new(1, [])

      check(key, draws, context, &block(resource, pinned, &1), fn draw ->
        built =
          case draw do
            %{row: row} ->
              Map.put(
                built,
                :row,
                Given.seed(resource, Generator.unique(row, resource), built.tenant)
              )

            _draw ->
              built
          end

        example = %{key: key, on: :row, values: %{input: draw.input}}

        case contracted(resource, name, example, built) do
          {:passed_over, why} ->
            Process.put({__MODULE__, key}, why)
            :ok

          result ->
            :counters.add(kept, 1, 1)
            declared!(result, declared)
        end
      end)

      why = Process.delete({__MODULE__, key})

      if why != nil and :counters.get(kept, 1) == 0 do
        raise ExUnit.AssertionError,
          message: "#{inspect(resource)}.#{name}: no draw was kept in #{runs()} runs: #{why}"
      end

      :ok
    end

    defp contracted(resource, name, example, built) do
      case Enum.find(breakable(resource, name), &broken?(&1, built)) do
        nil ->
          Invariants.Check.strict(fn -> Runner.action(resource, name, example, built) end)

        invariant ->
          {:passed_over, "the drawn row breaks #{invariant.name}"}
      end
    rescue
      error in Violated ->
        if error.check == :requires and error.subject == "#{inspect(resource)}.#{name}",
          do: {:passed_over, "requires #{error.function} refuses it"},
          else: reraise(error, __STACKTRACE__)
    end

    # The drawn row, or any row of another resource the invariant is about.
    defp broken?(%{on: on, resource: resource} = invariant, built) do
      keys =
        cond do
          on != resource -> :all
          row = built[:row] -> [Invariants.Rows.key(on, row)]
          true -> []
        end

      match?({:ok, [_ | _]}, Invariants.Rows.broken(invariant, built.tenant.id, keys))
    end

    defp declared!(_result, nil), do: :ok

    defp declared!(result, declared) do
      outcome = with {:ok, _value} <- result, do: :ok

      if outcome in declared,
        do: :ok,
        else: {:error, "returned #{inspect(result)}, not one of #{inspect(declared)}"}
    end

    @doc false
    @type run :: (term() -> :ok | {:error, String.t()})

    @spec check(String.t(), StreamData.t(term()), map(), (term() -> String.t()), run()) :: :ok
    def check(key, generator, context, reproduce, run),
      do: check_runs(runs(), key, generator, context, reproduce, run)

    @doc false
    @spec check_runs(
            pos_integer(),
            String.t(),
            StreamData.t(term()),
            map(),
            (term() -> String.t()),
            run()
          ) ::
            :ok
    def check_runs(max_runs, key, generator, context, reproduce, run) do
      seed = ExUnit.configuration()[:seed]

      options = [
        initial_seed: {0, 0, seed},
        initial_size: Lagrange.Config.fetch_env!(:stream_data, :initial_size),
        max_runs: max_runs,
        max_run_time: Lagrange.Config.fetch_env!(:stream_data, :max_run_time),
        max_shrinking_steps: Lagrange.Config.fetch_env!(:stream_data, :max_shrinking_steps)
      ]

      case StreamData.check_all(generator, options, &attempt(run, &1)) do
        {:ok, _result} ->
          :ok

        {:error, %{shrunk_failure: {draw, reason}, successful_runs: runs}} ->
          raise ExUnit.AssertionError,
            message: """
            #{key}: #{reason}
            after #{runs} passing runs. Seed #{seed}: mix test #{Path.relative_to_cwd(context.file)}:#{context.line} --seed #{seed}
            Shrunk draw: #{inspect(draw, limit: :infinity, printable_limit: :infinity)}

            #{reproduce.(draw)}
            """
      end
    end

    @doc false
    @spec runs() :: pos_integer()
    def runs, do: Lagrange.Examples.Gate.runs()

    defp attempt(run, draw) do
      case run.(draw) do
        :ok -> {:ok, nil}
        {:error, reason} -> {:error, {draw, reason}}
      end
    rescue
      error -> {:error, {draw, Exception.message(error)}}
    end

    @doc false
    @spec block(module(), map(), map()) :: String.t()
    def block(resource, pinned, draw) do
      name = :"any_input_#{ExUnit.configuration()[:seed]}"
      row = Map.get(draw, :row)

      {sibling?, input} =
        Enum.map_reduce(draw.input, false, fn {field, value}, sibling? ->
          case reference(resource, field, value, pinned, row) do
            {:sibling, ref} -> {{field, ref}, true}
            {:ok, ref} -> {{field, ref}, sibling?}
          end
        end)
        |> then(fn {input, sibling?} -> {sibling?, Map.new(input)} end)

      given =
        [
          row && {:row, {resource, Map.drop(row, Map.keys(pinned))}},
          sibling? && {:sibling, {resource, %{}}}
        ]
        |> Enum.filter(& &1)

      lines =
        [
          given != [] && "given(#{show(given)})",
          row && "on(:row)",
          input != %{} && "input(#{show(input)})"
        ]
        |> Enum.filter(& &1)

      """
      example #{inspect(name)} do
      #{Enum.join(lines, "\n")}
      end
      """
      |> Code.format_string!()
      |> IO.iodata_to_binary()
    end

    defp reference(resource, field, value, pinned, row) do
      cond do
        not Map.has_key?(pinned, field) or pinned[field] != value -> {:ok, value}
        field in tenant_keys(resource) -> {:ok, {:given, :tenant, :id}}
        row != nil -> {:ok, {:given, :row, field}}
        true -> {:sibling, {:given, :sibling, field}}
      end
    end

    defp tenant_keys(resource) do
      content =
        with true <- Lagrange.Resource in Spark.extensions(resource),
             {:ok, key} <- Lagrange.Resource.Info.tenant_content_key(resource) do
          [key]
        else
          _ -> []
        end

      named = if Ash.Resource.Info.attribute(resource, :tenant_id), do: [:tenant_id], else: []
      content ++ List.wrap(Ash.Resource.Info.multitenancy_attribute(resource)) ++ named
    end

    defp show(value), do: inspect(value, limit: :infinity, printable_limit: :infinity)

    defp literals(companion) do
      for %{name: name} = meta <- Info.examples(companion),
          not Map.has_key?(meta, :derived),
          values = companion.__lagrange_example__(name),
          {field, value} <- Map.new(values[:input] || %{}),
          not referenced?(value),
          reduce: %{} do
        literals -> Map.update(literals, field, [value], &Enum.uniq([value | &1]))
      end
    end

    defp referenced?(%Lagrange.Examples.Draw{}), do: true
    defp referenced?(value) when is_tuple(value) and elem(value, 0) == :given, do: true
    defp referenced?(value) when is_list(value), do: Enum.any?(value, &referenced?/1)

    defp referenced?(value) when is_map(value) and not is_struct(value),
      do: Enum.any?(value, fn {key, item} -> referenced?(key) or referenced?(item) end)

    defp referenced?(_value), do: false
  end
end
