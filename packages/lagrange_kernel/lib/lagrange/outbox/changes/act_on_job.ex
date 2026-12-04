defmodule Lagrange.Outbox.Changes.ActOnJob do
  @moduledoc """
  An operator's retry or discard of a receipt, acted on its latest job
  (`platform/FR-153`). A retry of a receipt whose job is gone inserts a
  fresh one with the effect's declared attempt budget.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  import Ecto.Query, only: [from: 2]

  alias Lagrange.Outbox
  alias Lagrange.Outbox.Attempt
  alias Lagrange.Outbox.Run

  @worker "Lagrange.Outbox.Workers.RunEffect"

  @impl true
  def init(opts) do
    if opts[:act] in [:retry, :discard],
      do: {:ok, opts},
      else: {:error, "act must be :retry or :discard"}
  end

  @impl true
  def change(changeset, opts, _context) do
    Ash.Changeset.after_action(changeset, fn _changeset, receipt ->
      case act(opts[:act], receipt, latest_job(receipt)) do
        :ok -> {:ok, receipt}
        {:ok, _job} -> {:ok, receipt}
        {:error, error} -> {:error, error}
      end
    end)
  end

  defp act(:retry, receipt, nil) do
    full = Ash.get!(Run, receipt.id, authorize?: false)
    Outbox.enqueue(full, Attempt.retry(full))
  end

  defp act(:retry, _receipt, job), do: Oban.retry_job(job)
  defp act(:discard, _receipt, nil), do: :ok
  defp act(:discard, _receipt, job), do: Oban.cancel_job(job)

  defp latest_job(receipt) do
    query =
      from(j in Oban.Job,
        where: j.worker == @worker,
        where:
          fragment("? @> ?", j.args, ^%{"receipt_id" => receipt.id}) or
            fragment("? @> ?", j.args, ^%{"run_id" => receipt.id}),
        order_by: [desc: j.id],
        limit: 1
      )

    Oban.Repo.one(Oban.config(), query)
  end
end
