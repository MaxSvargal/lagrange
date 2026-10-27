defmodule Lagrange.Effects.Outbox do
  @moduledoc """
  The platform's `Lagrange.Resource.Effects.Outbox` (`platform/FR-021`): a run
  row and its job, inserted in the caller's transaction.
  """
  @behaviour Lagrange.Resource.Effects.Outbox

  require Ash.Query

  alias Lagrange.Effects.Attempt
  alias Lagrange.Effects.Run
  alias Lagrange.Effects.Workers.RunEffect

  @impl true
  def record(entry) do
    attrs = %{
      effect: to_string(entry.effect),
      key: entry.key,
      resource: inspect(entry.resource),
      action: to_string(entry.action || :enqueue),
      tenant_id: entry.tenant_id,
      payload: entry.payload
    }

    with {:ok, run} <-
           Run
           |> Ash.Changeset.for_create(:record, attrs, authorize?: false)
           |> Ash.create(return_skipped_upsert?: true) do
      if run.__metadata__[:upsert_skipped] do
        {:ok, :duplicate}
      else
        with {:ok, _job} <- enqueue(run, entry.retry), do: {:ok, :recorded}
      end
    end
  end

  @doc "Inserts the job that attempts `run`, with `retry` attempts."
  @spec enqueue(Run.t(), pos_integer()) :: {:ok, Oban.Job.t()} | {:error, term()}
  def enqueue(run, retry) do
    %{"run_id" => run.id, "tenant_id" => run.tenant_id}
    |> RunEffect.new(max_attempts: retry)
    |> Oban.insert()
  end

  @impl true
  def recorded?(effect, key) do
    effect = to_string(effect)

    Run
    |> Ash.Query.filter(effect == ^effect and key == ^key)
    |> Ash.exists?(authorize?: false)
  end

  @impl true
  def run_due do
    Run
    |> Ash.Query.filter(state in [:pending, :retrying])
    |> Ash.Query.sort(inserted_at: :asc)
    |> Ash.read!(authorize?: false)
    |> Enum.each(fn run -> Attempt.run(run, final?: run.attempts + 1 >= Attempt.retry(run)) end)
  end
end
