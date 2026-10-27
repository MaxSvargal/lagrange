defmodule Lagrange.Effects.Attempt do
  @moduledoc """
  One attempt at a run (`platform/FR-021`): resolves the declared target,
  runs it or its bound fake, and records the outcome on the run.
  """
  @moduledoc tier: :internal
  require Logger

  alias Lagrange.Effects.Run
  alias Lagrange.Resource.Effects
  alias Lagrange.Resource.Effects.Info
  alias Lagrange.Resource.Span

  @doc "Attempts `run` once; `final?` discards it on failure."
  @spec run(Run.t(), keyword()) :: :ok | {:error, term()}
  def run(%Run{} = run, opts) do
    case attempt(run) do
      :ok ->
        mark(run, :done, nil)
        :ok

      {:error, reason} ->
        outcome = if Keyword.get(opts, :final?, false), do: :discarded, else: :retrying
        mark(run, outcome, describe(reason))
        {:error, reason}
    end
  end

  @doc "The declared attempt budget of `run`'s effect."
  @spec retry(Run.t()) :: pos_integer()
  def retry(%Run{} = run) do
    case declaration(run) do
      {:ok, effect} -> effect.retry
      {:error, _reason} -> 1
    end
  end

  defp attempt(run) do
    with {:ok, effect} <- declaration(run) do
      context = %{
        effect: effect.name,
        key: run.key,
        run_id: run.id,
        attempt: run.attempts + 1,
        resource: run.resource,
        action: run.action,
        tenant_id: run.tenant_id
      }

      Span.span(
        [:lagrange, :effect, effect.name],
        %{effect: effect.name, attempt: context.attempt, tenant_id: run.tenant_id},
        fn ->
          try do
            Effects.run(effect.name, effect.run, run.payload, context)
          rescue
            exception -> {:error, Exception.message(exception)}
          end
        end
      )
    end
  end

  defp declaration(run) do
    with {:ok, resource} <- existing_atom("Elixir." <> run.resource),
         {:ok, name} <- existing_atom(run.effect),
         %{} = effect <- Info.effect(resource, name) do
      {:ok, effect}
    else
      _missing -> {:error, "no effect #{run.effect} is declared on #{run.resource}"}
    end
  end

  defp existing_atom(string) do
    {:ok, String.to_existing_atom(string)}
  rescue
    ArgumentError -> :error
  end

  defp mark(run, outcome, error) do
    run
    |> Ash.Changeset.for_update(:attempted, %{outcome: outcome, error: error}, authorize?: false)
    |> Ash.update()
    |> case do
      {:ok, _run} -> :ok
      {:error, reason} -> Logger.error("effect run #{run.id} not marked: #{inspect(reason)}")
    end
  end

  defp describe(reason) when is_binary(reason), do: reason
  defp describe(reason), do: inspect(reason)
end
