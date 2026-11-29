# A dependent's test build compiles this package's test support without the
# optional test kit (`testing/FR-1337/S2`): the kit exists only beside it.
if Code.ensure_loaded?(LagrangeTestKit.Config) do
  defmodule Lagrange.Resource.Test.Invariants do
    @moduledoc """
    A property derived from each invariant a resource declares
    (`testing/FR-1050`).

        use Lagrange.Resource.Test.Invariants,
          resource: MyApp.Grant,
          tenant: {MySeeds, :tenant},
          inputs: %{pay_from: {MySeeds, :pay_from}}

    defines one property per invariant, over generated sequences of its
    `after` actions. Each step is run twice: once with no check, in a
    transaction that is rolled back, to scan every row the step would have
    left; then with the invariant's check, whose answer must be the scan's.
    A row the step changed, or the action's own record where no `keys` is
    declared, is one it touched. A row that `keys` leaves out and that was
    broken before the step may be refused or not: `keys` decides whether the
    step made it worse.

    `tenant` is called with no arguments and answers the tenant the rows are
    in. `seed` is called with the tenant and the generated attributes of one
    row and answers it; without one the row is from `Ash.Seed`. `inputs` maps
    an action to a function of the rows, the step's own first, and the
    generated inputs that answers the inputs, for one that names another row. The suite's case owns
    the database; the resource's data layer holds transactions.
    """

    alias Ash.Resource.Info
    alias Lagrange.Resource.Invariants.{Check, Invariant, Rows}

    defmodule Sink do
      @moduledoc false
      @behaviour Lagrange.Resource.Invariants.Sink

      @impl true
      def report(issue), do: send(self(), {Lagrange.Resource.Test.Invariants, issue})
    end

    defmacro __using__(opts) do
      resource = Macro.expand(Keyword.fetch!(opts, :resource), __CALLER__)

      properties =
        for invariant <- Lagrange.Resource.Invariants.Info.invariants(resource) do
          quote do
            property unquote("#{invariant.name}: the keyed check agrees with the full scan") do
              check all(
                      run <-
                        Lagrange.Resource.Test.Invariants.runs(
                          unquote(resource),
                          unquote(invariant.name)
                        ),
                      max_runs: Lagrange.Resource.Test.Invariants.max_runs()
                    ) do
                Lagrange.Resource.Test.Invariants.run!(
                  unquote(resource),
                  unquote(invariant.name),
                  run,
                  unquote(opts)
                )
              end
            end
          end
        end

      quote do
        use ExUnitProperties
        unquote_splicing(properties)
      end
    end

    @doc "The runs of one property: a quarter of the profile's, since a run is some twenty queries."
    @spec max_runs() :: pos_integer()
    def max_runs, do: max(div(Lagrange.Config.get_env(:stream_data, :max_runs, 100), 4), 1)

    @doc "Generates the rows and the steps of one run over invariant `name`."
    @spec runs(module(), atom()) :: StreamData.t(map())
    def runs(resource, name) do
      %{after: actions} = invariant!(resource, name)

      StreamData.fixed_map(%{
        rows: StreamData.list_of(Ash.Generator.seed_input(resource), length: 1..3),
        steps:
          StreamData.list_of(StreamData.bind(StreamData.member_of(actions), &step(resource, &1)),
            length: 1..4
          )
      })
    end

    defp step(resource, action) do
      StreamData.fixed_map(%{
        action: StreamData.constant(action),
        at: StreamData.non_negative_integer(),
        inputs: Ash.Generator.action_input(resource, action)
      })
    end

    @doc "Runs one generated run; raises naming the invariant at the step whose check the scan contradicts."
    @spec run!(module(), atom(), map(), keyword()) :: :ok
    def run!(resource, name, %{rows: rows, steps: steps}, opts) do
      LagrangeTestKit.Config.with_config(:lagrange_resource, %{
        Lagrange.Resource.Invariants => [sink: Sink]
      })

      invariant = invariant!(resource, name)
      tenant = call(opts[:tenant], [])
      seeded = Enum.map(rows, &seed(resource, tenant, &1, opts[:seed]))

      Enum.reduce(steps, seeded, &step(invariant, tenant, &2, &1, opts))

      :ok
    end

    defp step(%{resource: resource} = invariant, tenant, rows, step, opts) do
      rows = own_first(rows, step.at)
      create? = Info.action(resource, step.action).type == :create

      if rows == [] and not create? do
        rows
      else
        step = Map.update!(step, :inputs, &given(opts, step.action, rows, &1))
        before = scan(invariant, tenant)

        case unchecked(invariant, tenant, rows, step) do
          {:ok, row, left} ->
            answer = Check.only([invariant.name], fn -> act(resource, tenant, rows, step) end)
            issues = issues(Invariant.subject(invariant), [])
            verdict = touched(invariant, row, before, left)
            compare!(invariant, tenant, step, {answer, issues}, verdict, before)
            rows(rows, answer, resource, tenant)

          {:error, _invalid} ->
            rows
        end
      end
    end

    defp own_first([], _at), do: []

    defp own_first(rows, at) do
      {later, first} = Enum.split(rows, rem(at, length(rows)))
      first ++ later
    end

    defp given(opts, action, rows, inputs) do
      case Map.new(opts[:inputs] || %{})[action] do
        nil -> inputs
        fun -> call(fun, [rows, inputs])
      end
    end

    defp unchecked(%{resource: resource} = invariant, tenant, rows, step) do
      rolled_back =
        Ash.DataLayer.transaction(resource, fn ->
          step = Map.put(step, :opts, return_notifications?: true)

          case Check.only([], fn -> act(resource, tenant, rows, step) end) do
            {:ok, row, _notifications} ->
              Ash.DataLayer.rollback(resource, {:left, row, scan(invariant, tenant)})

            {:error, error} ->
              Ash.DataLayer.rollback(resource, error)
          end
        end)

      case rolled_back do
        {:error, {:left, row, left}} -> {:ok, row, left}
        {:error, error} -> {:error, error}
      end
    end

    defp act(resource, tenant, rows, %{action: action, inputs: inputs} = step) do
      opts = [tenant: tenant, authorize?: false, context: %{warn_on_transaction_hooks?: false}]
      run = Map.get(step, :opts, [])

      case Info.action(resource, action).type do
        :create ->
          resource |> Ash.Changeset.for_create(action, inputs, opts) |> Ash.create(run)

        :update ->
          rows |> hd() |> Ash.Changeset.for_update(action, inputs, opts) |> Ash.update(run)

        :destroy ->
          rows
          |> hd()
          |> Ash.Changeset.for_destroy(action, inputs, opts)
          |> Ash.destroy([return_destroyed?: true] ++ run)
      end
    end

    # Every row of `on` and of the resource, and the broken keys of `on`.
    defp scan(%{on: on, resource: resource} = invariant, tenant) do
      {:ok, broken} = Rows.broken(invariant, tenant, :all)
      rows = all(on, tenant)

      %{
        on: rows,
        resource: if(resource == on, do: rows, else: all(resource, tenant)),
        broken: MapSet.new(broken, & &1.key)
      }
    end

    defp all(resource, tenant) do
      resource
      |> Ash.Query.for_read(Info.primary_action!(resource, :read).name, %{},
        tenant: tenant,
        authorize?: false
      )
      |> Ash.read!(page: false)
      |> Map.new(
        &{Rows.key(resource, &1), Map.take(&1, Info.attribute_names(resource) |> Enum.to_list())}
      )
    end

    # `:broken` and `:kept` where the scan decides; `:either` where `keys` does.
    defp touched(invariant, row, before, left) do
      changed = for {key, value} <- left.on, before.on[key] != value, do: key
      own = if invariant.keys == nil, do: [Rows.key(invariant.on, row)], else: []
      broken = Enum.filter(Enum.uniq(changed ++ own), &(&1 in left.broken))

      cond do
        broken == [] -> :kept
        invariant.keys == nil or Enum.any?(broken, &(&1 not in before.broken)) -> :broken
        true -> :either
      end
    end

    defp compare!(invariant, tenant, step, {answer, issues}, verdict, before) do
      enforcement = Invariant.enforcement(invariant, tenant)

      problem =
        case {enforcement, answer, verdict} do
          {:refuse, {:error, error}, verdict} ->
            refused(invariant, tenant, error, verdict, before)

          {:refuse, {:ok, _row}, :broken} ->
            "committed a broken row the action touched"

          {:refuse, {:ok, _row}, _kept} ->
            nil

          {_lenient, {:error, error}, _verdict} ->
            "returned an error: " <> Exception.message(error)

          {:report, {:ok, _row}, verdict} ->
            reported(issues, verdict)

          {:off, {:ok, _row}, _verdict} ->
            if issues != [], do: "reported while it is off"
        end

      if problem do
        raise ExUnit.AssertionError,
          message:
            "invariant #{inspect(invariant.name)} of #{inspect(invariant.resource)}: " <>
              "#{inspect(step.action)} with #{inspect(step.inputs)} #{problem}"
      end
    end

    defp refused(_invariant, _tenant, _error, :kept, _before),
      do: "was refused, and no row it touched is broken"

    defp refused(invariant, tenant, error, _broken, before) do
      cond do
        not (Exception.message(error) =~ invariant.explain) ->
          "failed without the explained text: " <> Exception.message(error)

        Map.drop(scan(invariant, tenant), [:broken]) != Map.drop(before, [:broken]) ->
          "was refused and left a row written"

        true ->
          nil
      end
    end

    defp reported([], :broken), do: "reported no broken row the action touched"
    defp reported([_ | _], :kept), do: "reported, and no row it touched is broken"
    defp reported(_issues, _verdict), do: nil

    defp issues(subject, found) do
      receive do
        {__MODULE__, %{invariant: ^subject} = issue} -> issues(subject, [issue | found])
        {__MODULE__, _other} -> issues(subject, found)
      after
        0 -> found
      end
    end

    defp rows(rows, {:error, _error}, resource, tenant), do: reload(rows, resource, tenant)

    defp rows(rows, {:ok, row}, resource, tenant) do
      keys = Info.primary_key(resource)
      rows = Enum.reject(rows, &(Map.take(&1, keys) == Map.take(row, keys)))
      reload(rows ++ [row], resource, tenant)
    end

    defp reload(rows, resource, tenant) do
      Enum.flat_map(rows, fn row ->
        key = Map.take(row, Info.primary_key(resource))

        case Ash.get(resource, key, tenant: tenant, authorize?: false, not_found_error?: false) do
          {:ok, nil} -> []
          {:ok, row} -> [row]
        end
      end)
    end

    defp seed(resource, tenant, attributes, nil) do
      attributes =
        case Info.multitenancy_attribute(resource) do
          nil -> attributes
          attribute -> Map.put(attributes, attribute, tenant)
        end

      # A shrunk run seeds its rows again, under keys of its own.
      generated =
        for key <- Info.primary_key(resource), Info.attribute(resource, key).default, do: key

      Ash.Seed.seed!(resource, Map.drop(attributes, generated), tenant: tenant)
    end

    defp seed(_resource, tenant, attributes, seed), do: call(seed, [tenant, attributes])

    defp call(nil, []), do: nil
    defp call({module, function}, args), do: apply(module, function, args)
    defp call(function, args) when is_function(function), do: apply(function, args)

    defp invariant!(resource, name) do
      Lagrange.Resource.Invariants.Info.invariant(resource, name) ||
        raise ArgumentError, "#{inspect(resource)} declares no invariant #{inspect(name)}"
    end
  end
end
