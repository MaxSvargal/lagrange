if Mix.env() == :test do
  defmodule Lagrange.Examples.ActionLaws do
    @moduledoc """
    The property each declared action law derives (`testing/FR-1265`), over
    rows and inputs drawn from the resource's declarations as the product's
    member of a fresh tenant. `idempotent :a`: running `:a` twice with one
    input leaves the row running it once leaves, attributes the action sets
    on every write (an `update_default`) aside. `inverse :u, of: :d,
    measure: m`: `m` after `:d` then `:u` equals `m` before `:d`; `:u` gets
    `:d`'s inputs where it takes the same names. A draw whose first action
    refuses proves nothing and is passed over. A failing draw prints the
    row, the inputs and both values.
    """
    @moduledoc tier: :internal

    alias Lagrange.Examples.{Generator, Given, Info, Properties, Runner}
    alias Lagrange.Resource.Invariants.Law

    @doc "Checks `law` of `resource`; `:ok`, or raises with the shrunk draw."
    @spec check(module(), Law.t(), map(), keyword()) :: :ok
    def check(resource, %Law{} = law, context, opts \\ []) do
      built = Given.base(:member, opts[:product])
      pinned = Given.references(resource, built.tenant)

      draws =
        StreamData.fixed_map(%{
          row: Generator.row(resource, pinned),
          input: Generator.input(resource, law.of || law.action, pinned),
          undo: Generator.input(resource, law.action, pinned)
        })

      Properties.check(Law.subject(resource, law), draws, context, &reproduce/1, fn draw ->
        row = Given.seed(resource, Generator.unique(draw.row, resource), built.tenant)
        run(law, resource, row, draw, built)
      end)
    end

    defp run(%Law{kind: :idempotent, action: action}, resource, row, draw, built) do
      with {:ok, once} <- call(resource, action, row, draw.input, built),
           {:ok, twice} <- call(resource, action, once, draw.input, built) do
        {first, second} = {kept(resource, once), kept(resource, twice)}

        if first == second,
          do: :ok,
          else:
            {:error,
             "#{inspect(action)} twice differs from once: after one #{inspect(first)}, " <>
               "after two #{inspect(second)}"}
      else
        _refused -> :ok
      end
    end

    defp run(
           %Law{kind: :inverse, action: undo, of: action, measure: measure},
           resource,
           row,
           draw,
           built
         ) do
      before = measure(resource, row, measure)
      undo_input = Map.merge(draw.undo, Map.take(draw.input, Map.keys(draw.undo)))

      case call(resource, action, row, draw.input, built) do
        {:ok, done} ->
          case call(resource, undo, done, undo_input, built) do
            {:ok, undone} ->
              compare(before, measure(resource, undone, measure), action, undo)

            refused ->
              {:error, "#{inspect(undo)} after #{inspect(action)} returned #{inspect(refused)}"}
          end

        _refused ->
          :ok
      end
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

    defp measure(resource, row, expression) do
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
