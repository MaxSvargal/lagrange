defmodule Lagrange.Outbox.Workers.RunEffect do
  @moduledoc """
  Attempts one effect (`platform/FR-021`, `platform/FR-152`): locks the
  receipt, finishes when it is done, else runs the target and marks the
  receipt done in the lock's transaction. The job holds the attempts and
  errors; Oban's backoff paces them. A job inserted before the receipt
  shape names it `run_id`.
  """
  @moduledoc tier: :internal
  use Oban.Worker, queue: :effects

  require Ash.Query

  alias Lagrange.Outbox.Attempt
  alias Lagrange.Outbox.Run

  @impl Oban.Worker
  def perform(%Oban.Job{args: args, attempt: attempt}) do
    id = args["receipt_id"] || args["run_id"]

    case Ash.transact(Run, fn -> {:attempted, attempt_locked(id, attempt)} end) do
      {:ok, {:attempted, outcome}} -> outcome
      {:error, reason} -> {:error, reason}
    end
  end

  defp attempt_locked(id, attempt) do
    Run
    |> Ash.Query.filter(id == ^id)
    |> Ash.Query.lock("FOR UPDATE")
    |> Ash.read_one(authorize?: false)
    |> case do
      {:ok, nil} -> {:cancel, {:receipt_not_found, id}}
      {:ok, %Run{done_at: %DateTime{}}} -> :ok
      {:ok, receipt} -> run(receipt, attempt)
      {:error, reason} -> {:error, reason}
    end
  end

  defp run(receipt, attempt) do
    with :ok <- Attempt.run(receipt, attempt),
         {:ok, _done} <- Ash.update(receipt, %{}, action: :done, authorize?: false) do
      :ok
    end
  end
end
