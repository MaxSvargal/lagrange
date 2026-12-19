if Mix.env() == :test do
  defmodule Lagrange.Examples.TenantRows do
    @moduledoc """
    The rows one tenant holds, for a law that compares two states
    (`verification/FR-1244`): every row of the tenant-scoped resources of a
    set of domains, as a map of resource, primary key and kept attributes. A
    generated value (a function default, an `update_default`) is left out,
    and a primary key that is none of the rows held before reads `:new`.
    """
    @moduledoc tier: :internal

    alias Ash.Resource.Info
    alias Lagrange.Examples.Given

    @type rows :: [{module(), term(), map()}]

    @doc "The tenant-scoped resources with a primary read of `modules`, domains or resources."
    @spec resources([module()]) :: [module()]
    def resources(modules) do
      modules
      |> Enum.flat_map(&if Info.resource?(&1), do: [&1], else: Ash.Domain.Info.resources(&1))
      |> Enum.uniq()
      |> Enum.filter(
        &(Given.tenant_keys(&1) != [] and Info.primary_action(&1, :read) != nil and
            Ash.DataLayer.data_layer_can?(&1, :read))
      )
    end

    @doc """
    The resources a law of `resource` compares (`verification/FR-10454`):
    its domain's, those its relationships reach and those of `moves`.
    """
    @spec compared(module(), [module()]) :: [module()]
    def compared(resource, moves) do
      reached = resource |> Info.relationships() |> Enum.map(& &1.destination)
      resources([resource, Info.domain(resource) | reached ++ moves])
    end

    @doc "Whether `rows`, as `rows/2` named them over `before`, add, change or drop a row of `moves`."
    @spec moved?(rows(), [Ash.Resource.record()], [module()]) :: boolean()
    def moved?(_rows, _before, []), do: false

    def moved?(rows, before, moves) do
      moving = resources(moves)

      rows
      |> MapSet.new()
      |> MapSet.symmetric_difference(MapSet.new(rows(before, before)))
      |> Enum.any?(&(elem(&1, 0) in moving))
    end

    @doc "Raises unless `moves` is empty or a draw of `subject` counted on `moved` moved a row of it."
    @spec moved!(String.t(), [module()], :counters.counters_ref()) :: :ok
    def moved!(subject, moves, moved) do
      if moves != [] and :counters.get(moved, 1) == 0 do
        raise ExUnit.AssertionError,
          message:
            "#{subject}: no draw moved a row of #{inspect(moves)} in " <>
              "#{Lagrange.Examples.Properties.runs()} runs"
      end

      :ok
    end

    @doc "The records of `resources` in `built`'s tenant."
    @spec records([module()], map()) :: [Ash.Resource.record()]
    def records(resources, %{tenant: tenant} = built) do
      for resource <- resources,
          record <- Ash.read!(resource, scope: built.scope, authorize?: false, page: false),
          Enum.all?(
            Given.tenant_keys(resource),
            &(to_string(Map.get(record, &1)) == to_string(tenant.id))
          ),
          do: record
    end

    @doc "`records` as comparable rows, sorted; a key none of `before` holds reads `:new`."
    @spec rows([Ash.Resource.record()], [Ash.Resource.record()]) :: rows()
    def rows(records, before) do
      held = MapSet.new(before, &{&1.__struct__, key(&1)})

      fresh =
        for record <- records,
            not MapSet.member?(held, {record.__struct__, key(record)}),
            do: record

      generated = MapSet.new(fresh, &key/1)

      records
      |> Enum.map(fn %resource{} = record ->
        name = if MapSet.member?(held, {resource, key(record)}), do: key(record), else: :new
        {resource, name, record |> kept() |> Map.new(&named(&1, generated))}
      end)
      |> Enum.sort()
    end

    @doc "The rows of `left` that `right` lacks."
    @spec missing(rows(), rows()) :: rows()
    def missing(left, right), do: left -- right

    @doc "`rows`, one line each."
    @spec show(rows()) :: String.t()
    def show(rows) do
      Enum.map_join(rows, "; ", fn {resource, key, values} ->
        "#{inspect(resource)} #{inspect(key)} #{inspect(values, limit: :infinity)}"
      end)
    end

    @doc """
    What `fun` answers and the rows it leaves, with its writes undone: rolled
    back where the data layer transacts, put back row by row elsewhere.
    """
    @spec trial([module()], map(), (-> result)) :: {result, rows()} when result: term()
    def trial(resources, built, fun) do
      before = records(resources, built)
      run = fn -> {fun.(), rows(records(resources, built), before)} end

      case Enum.filter(resources, &Ash.DataLayer.data_layer_can?(&1, :transact)) do
        [] ->
          answer = run.()
          restore(before, records(resources, built))
          answer

        transacting ->
          rolled_back(transacting, run)
      end
    end

    # A refusal inside the transaction may have rolled it back already.
    defp rolled_back(resources, run) do
      Ash.transaction(resources, fn ->
        Process.put(__MODULE__, run.())
        Ash.DataLayer.rollback(resources, :undo)
      end)

      Process.delete(__MODULE__) || {[:refused], []}
    end

    defp restore(before, now) do
      held = Map.new(before, &{{&1.__struct__, key(&1)}, &1})
      left = Map.new(now, &{{&1.__struct__, key(&1)}, &1})

      for {at, record} <- left, not is_map_key(held, at), do: delete(record)

      for {at, record} <- held do
        case left do
          %{^at => changed} ->
            if attributes(changed) != attributes(record),
              do: Ash.Seed.update!(changed, attributes(record))

          _gone ->
            Ash.Seed.seed!(record)
        end
      end

      :ok
    end

    defp delete(%resource{} = record) do
      changeset = %{
        Ash.Changeset.new(record)
        | action_type: :destroy,
          domain: Info.domain(resource),
          tenant: record.__metadata__[:tenant],
          to_tenant: record.__metadata__[:tenant]
      }

      :ok = Ash.DataLayer.destroy(resource, changeset)
    end

    defp attributes(%resource{} = record),
      do: Map.take(record, Enum.map(Info.attributes(resource), & &1.name))

    defp key(%resource{} = record) do
      case Info.primary_key(resource) do
        [name] -> Map.get(record, name)
        names -> Map.take(record, names)
      end
    end

    defp kept(%resource{} = record) do
      for %{name: name, update_default: update_default, default: default, primary_key?: false} <-
            Info.attributes(resource),
          is_nil(update_default),
          not generated?(default),
          do: {name, Map.get(record, name)}
    end

    defp generated?(default), do: is_function(default) or match?({_m, _f, _a}, default)

    defp named({name, value}, generated) do
      {name, if(MapSet.member?(generated, value), do: :new, else: plain(value))}
    end

    defp plain(%Decimal{} = value), do: Decimal.normalize(value)
    defp plain(value), do: value
  end
end
