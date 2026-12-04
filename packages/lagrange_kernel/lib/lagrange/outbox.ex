defmodule Lagrange.Outbox do
  @moduledoc """
  The transactional outbox of declared side effects (`platform/FR-021`): one
  receipt per tenant, effect and key, recorded with its job in the caller's
  transaction (`platform/FR-152`), the worker that attempts it, and the
  operator's retry and discard of the job (`platform/FR-153`). It is
  the platform's `Lagrange.Resource.Effects.Outbox`.
  """
  @moduledoc tier: :public
  use Lagrange.Domain,
    ash: [otp_app: :lagrange_kernel],
    boundary: [check: [in: false, out: false]]

  @behaviour Lagrange.Resource.Effects.Outbox

  require Ash.Query

  alias Lagrange.Outbox.Run
  alias Lagrange.Outbox.Workers.RunEffect

  resources do
    resource Lagrange.Outbox.Run do
      define(:list_runs, action: :read)
      define(:get_run, action: :read, get_by: [:id])
      define(:retry_run, action: :retry)
      define(:discard_run, action: :discard)
    end

    resource(Lagrange.Outbox.SignalReceipt)
  end

  @impl Lagrange.Resource.Effects.Outbox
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

  @doc "Inserts the job that attempts `receipt`'s effect, with `retry` attempts."
  @spec enqueue(Run.t(), pos_integer()) :: {:ok, Oban.Job.t()} | {:error, term()}
  def enqueue(receipt, retry) do
    %{"receipt_id" => receipt.id, "tenant_id" => receipt.tenant_id}
    |> RunEffect.new(max_attempts: retry)
    |> Oban.insert()
  end

  @doc """
  Whether `effect` has a run for `key` in `tenant_id` (`platform/FR-140`).
  An effect recorded under a tenant is a tenant effect: asked about without
  a tenant, it raises `ArgumentError` rather than answer from every tenant.
  """
  @impl Lagrange.Resource.Effects.Outbox
  @spec recorded?(atom() | String.t(), String.t(), String.t() | nil) :: boolean()
  def recorded?(effect, key, tenant_id \\ nil)

  def recorded?(effect, key, nil) do
    effect = to_string(effect)

    if Run |> Ash.Query.filter(effect == ^effect and not is_nil(tenant_id)) |> any_run?() do
      raise ArgumentError,
            "effect #{effect} is recorded per tenant: pass the tenant to Lagrange.Outbox.recorded?/3"
    end

    Run
    |> Ash.Query.filter(effect == ^effect and key == ^key and is_nil(tenant_id))
    |> any_run?()
  end

  def recorded?(effect, key, tenant_id) do
    effect = to_string(effect)

    Run
    |> Ash.Query.filter(effect == ^effect and key == ^key and tenant_id == ^tenant_id)
    |> any_run?()
  end

  defp any_run?(query), do: Ash.exists?(query, authorize?: false)

  @impl Lagrange.Resource.Effects.Outbox
  def run_due do
    Oban.drain_queue(queue: :effects, with_scheduled: true)
    :ok
  end
end
