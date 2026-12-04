defmodule Lagrange.Outbox.Attempt do
  @moduledoc """
  One attempt at a recorded effect (`platform/FR-021`): resolves the
  declared target and runs it or its bound fake. The job that calls it
  records the outcome.
  """
  @moduledoc tier: :internal

  alias Lagrange.Outbox.Run
  alias Lagrange.Resource.Effects
  alias Lagrange.Resource.Effects.Info
  alias Lagrange.Resource.Span

  @doc "Runs `receipt`'s effect once, as attempt number `attempt`."
  @spec run(Run.t(), pos_integer()) :: :ok | {:error, term()}
  def run(%Run{} = receipt, attempt) do
    with {:ok, effect} <- declaration(receipt) do
      context = %{
        effect: effect.name,
        key: receipt.key,
        run_id: receipt.id,
        attempt: attempt,
        resource: receipt.resource,
        action: receipt.action,
        tenant_id: receipt.tenant_id
      }

      Span.span(
        [:lagrange, :effect, effect.name],
        %{effect: effect.name, attempt: attempt, tenant_id: receipt.tenant_id},
        fn ->
          try do
            Effects.run(effect.name, effect.run, receipt.payload, context)
          rescue
            exception -> {:error, Exception.message(exception)}
          end
        end
      )
    end
  end

  @doc "The declared attempt budget of `receipt`'s effect."
  @spec retry(Run.t()) :: pos_integer()
  def retry(%Run{} = receipt) do
    case declaration(receipt) do
      {:ok, effect} -> effect.retry
      {:error, _reason} -> 1
    end
  end

  defp declaration(receipt) do
    with {:ok, resource} <- existing_atom("Elixir." <> receipt.resource),
         {:ok, name} <- existing_atom(receipt.effect),
         %{} = effect <- Info.effect(resource, name) do
      {:ok, effect}
    else
      _missing -> {:error, "no effect #{receipt.effect} is declared on #{receipt.resource}"}
    end
  end

  defp existing_atom(string) do
    {:ok, String.to_existing_atom(string)}
  rescue
    ArgumentError -> :error
  end
end
