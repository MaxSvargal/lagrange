if Mix.env() == :test do
  defmodule Lagrange.Examples.ActionLaws do
    @moduledoc """
    The property each declared action law derives (`testing/FR-1265`), over
    rows drawn with their lines and inputs drawn from the resource's
    declarations as the product's member of a fresh tenant
    (`verification/FR-10454`). `idempotent :a`: running `:a` twice with one
    input leaves the row and the rows the law compares as running it once
    leaves them, attributes the action sets on every write (an
    `update_default`) aside. `inverse :u, of: :d, measure: m`: `m`, read with
    the calculations and aggregates it names loaded, after `:d` then `:u`
    equals `m` before `:d`; `:u` gets `:d`'s inputs where it takes the same
    names. A draw whose first action refuses proves nothing and is passed
    over; with `on:`, a law whose action moved no row of it in any draw
    fails. A failing draw prints the row, the inputs and both values.
    """
    @moduledoc tier: :internal

    alias Lagrange.Examples.{Generator, Given, Info, Properties, Runner, TenantRows}
    alias Lagrange.Resource.Invariants.Law

    @doc "Checks `law` of `resource`; `:ok`, or raises with the shrunk draw."
    @spec check(module(), Law.t(), map(), keyword()) :: :ok
    def check(resource, %Law{} = law, context, opts \\ []) do
      built = Given.base(:member, opts[:product])
      pinned = Given.references(resource, built.tenant)

      setting = %{
        built: built,
        compared: TenantRows.compared(resource, law.on),
        moves: law.on,
        moved: :counters.new(1, [])
      }

      draws =
        StreamData.fixed_map(%{
          row: Generator.document(resource, pinned),
          input: Generator.input(resource, law.of || law.action, pinned),
          undo: Generator.input(resource, law.action, pinned)
        })

      Properties.check(Law.subject(resource, law), draws, context, &reproduce/1, fn draw ->
        row = Given.document(resource, draw.row, built.tenant)
        run(law, resource, row, draw, setting)
      end)

      TenantRows.moved!(Law.subject(resource, law), law.on, setting.moved)
    end

    defp run(%Law{kind: :idempotent, action: action}, resource, row, draw, setting) do
      before = records(setting)

      with {:ok, once} <- call(resource, action, row, draw.input, setting.built),
           left = moved(setting, before),
           {:ok, twice} <- call(resource, action, once, draw.input, setting.built) do
        right = TenantRows.rows(records(setting), before)
        {first, second} = {kept(resource, once), kept(resource, twice)}

        if first == second and left == right,
          do: :ok,
          else:
            {:error,
             "#{inspect(action)} twice differs from once: after one #{inspect(first)}, " <>
               "after two #{inspect(second)}; the second left " <>
               "#{TenantRows.show(TenantRows.missing(right, left))}"}
      else
        _refused -> :ok
      end
    end

    defp run(
           %Law{kind: :inverse, action: undo, of: action, measure: measure},
           resource,
           row,
           draw,
           setting
         ) do
      before = measure(resource, row, measure, setting.built)
      held = records(setting)
      undo_input = Map.merge(draw.undo, Map.take(draw.input, Map.keys(draw.undo)))

      case call(resource, action, row, draw.input, setting.built) do
        {:ok, done} ->
          moved(setting, held)

          case call(resource, undo, done, undo_input, setting.built) do
            {:ok, undone} ->
              after_undo = measure(resource, undone, measure, setting.built)
              compare(before, after_undo, action, undo)

            refused ->
              {:error, "#{inspect(undo)} after #{inspect(action)} returned #{inspect(refused)}"}
          end

        _refused ->
          :ok
      end
    end

    defp records(setting), do: TenantRows.records(setting.compared, setting.built)

    defp moved(setting, before) do
      rows = TenantRows.rows(records(setting), before)
      if TenantRows.moved?(rows, before, setting.moves), do: :counters.add(setting.moved, 1, 1)
      rows
    end

    defp compare(same, same, _action, _undo), do: :ok

    defp compare(before, after_undo, action, undo) do
      {:error,
       "#{inspect(undo)} does not undo #{inspect(action)}: the measure was #{inspect(before)} " <>
         "before #{inspect(action)}, #{inspect(after_undo)} after #{inspect(undo)}"}
    end

    defp call(resource, action, row, input, built) do
      example = %{key: Info.key({resource, action}, :law), on: :row, values: %{input: input}}

      case Runner.action(resource, action, example, Map.put(built, :row, row)) do
        {:ok, _record} ->
          Ash.get(resource, Map.take(row, primary_key(resource)),
            authorize?: false,
            scope: built.scope
          )

        refused ->
          refused
      end
    end

    defp primary_key(resource), do: Ash.Resource.Info.primary_key(resource)

    defp kept(resource, row) do
      volatile =
        for attribute <- Ash.Resource.Info.attributes(resource),
            attribute.update_default != nil,
            do: attribute.name

      resource
      |> Ash.Resource.Info.attributes()
      |> Enum.map(& &1.name)
      |> Kernel.--(volatile)
      |> then(&Map.take(row, &1))
    end

    defp measure(resource, row, expression, built) do
      loaded =
        for %Ash.Query.Ref{attribute: name, relationship_path: []} <-
              Ash.Filter.list_refs(expression),
            is_atom(name),
            Ash.Resource.Info.calculation(resource, name) ||
              Ash.Resource.Info.aggregate(resource, name),
            uniq: true,
            do: name

      row = Ash.load!(row, loaded, scope: built.scope, authorize?: false)

      case Ash.Expr.eval(expression, record: row, resource: resource) do
        {:ok, value} -> value
        other -> {:unmeasured, other}
      end
    end

    defp reproduce(draw) do
      "Row: #{inspect(draw.row, limit: :infinity)}\nInput: #{inspect(draw.input, limit: :infinity)}" <>
        "\nUndo input: #{inspect(draw.undo, limit: :infinity)}"
    end
  end
end
