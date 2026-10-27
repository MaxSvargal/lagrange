defmodule Lagrange.Resource.Effects.Verifiers.Declarations do
  @moduledoc """
  Refuses an effect on an unknown action or type, on an action that runs
  outside a transaction, or with a `run:` module lacking `run/2`
  (`platform/FR-021`).
  """
  @moduledoc tier: :internal
  use Spark.Dsl.Verifier

  alias Lagrange.Resource.Effects.Declared
  alias Lagrange.Resource.Effects.Transformers.AddRecord
  alias Spark.Dsl.Verifier
  alias Spark.Error.DslError

  @types [:create, :update, :destroy]
  @kinds [:action | @types]

  @impl true
  def verify(dsl) do
    resource = Verifier.get_persisted(dsl, :module)

    actions =
      dsl
      |> Verifier.get_entities([:actions])
      |> Enum.filter(&(Map.get(&1, :type) in @kinds))

    dsl
    |> Verifier.get_entities([:effects])
    |> Enum.filter(&is_struct(&1, Declared))
    |> Enum.flat_map(&problems(&1, actions))
    |> case do
      [] ->
        :ok

      [{effect, message} | _rest] ->
        {:error,
         DslError.exception(
           module: resource,
           path: [:effects, effect.name],
           message: message
         )}
    end
  end

  defp problems(effect, actions) do
    names = Enum.map(actions, & &1.name)

    unknown =
      for on <- effect.on, on not in @types and on not in names do
        {effect, "effect #{inspect(effect.name)} names unknown action #{inspect(on)}"}
      end

    outside =
      for action <- actions,
          AddRecord.applies_to?(effect, action),
          Map.get(action, :transaction?, true) == false do
        {effect,
         "effect #{inspect(effect.name)} is on #{inspect(action.name)}, " <>
           "which runs outside a transaction"}
      end

    unknown ++ outside ++ target(effect)
  end

  defp target(%Declared{run: run} = effect) do
    case Code.ensure_compiled(run) do
      {:module, ^run} ->
        if function_exported?(run, :run, 2),
          do: [],
          else: [{effect, "#{inspect(run)} does not define run/2"}]

      {:error, _reason} ->
        [{effect, "#{inspect(run)} is not a module"}]
    end
  end
end
