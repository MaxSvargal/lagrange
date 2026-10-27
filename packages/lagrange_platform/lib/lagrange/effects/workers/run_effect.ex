defmodule Lagrange.Effects.Workers.RunEffect do
  @moduledoc """
  Attempts one effect run (`platform/FR-021`); Oban's backoff paces the
  attempts and the run row records them.
  """
  @moduledoc tier: :internal
  use Oban.Worker, queue: :effects

  alias Lagrange.Effects.Attempt
  alias Lagrange.Effects.Run

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"run_id" => id}, attempt: attempt, max_attempts: max}) do
    case Ash.get(Run, id, authorize?: false) do
      {:ok, %Run{state: state}} when state in [:done, :discarded] -> :ok
      {:ok, run} -> Attempt.run(run, final?: attempt >= max)
      {:error, reason} -> {:cancel, {:run_not_found, id, reason}}
    end
  end
end
