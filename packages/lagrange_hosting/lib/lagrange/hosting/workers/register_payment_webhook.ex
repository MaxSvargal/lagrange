defmodule Lagrange.Hosting.Workers.RegisterPaymentWebhook do
  @moduledoc """
  Registers a project's Stripe webhook endpoint off the change that asked for
  it (`sandbox/FR-245`): a `STRIPE_SECRET_KEY` put or removed, a production
  publish, or a declaration of `STRIPE_WEBHOOK_SECRET`. Unique on the project,
  so triggers coalesce; a failure is recorded and retried with backoff.
  """
  @moduledoc tier: :public
  use Oban.Worker,
    queue: :payment_webhooks,
    max_attempts: 10,
    unique: [keys: [:project_ref], states: [:available, :scheduled], period: :infinity]

  require Logger

  alias Lagrange.Hosting.PaymentWebhook

  @doc "Asks for `project_ref`'s endpoint to be brought up to date. Never fails its caller."
  @spec enqueue(String.t()) :: :ok
  def enqueue(project_ref) when is_binary(project_ref) do
    case %{"project_ref" => project_ref} |> new() |> Oban.insert() do
      {:ok, _job} -> :ok
      {:error, reason} -> skipped(project_ref, reason)
    end
  rescue
    error -> skipped(project_ref, Exception.message(error))
  end

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"project_ref" => project_ref}}),
    do: PaymentWebhook.register(project_ref)

  defp skipped(project_ref, reason) do
    Logger.warning("payment webhook of project #{project_ref} not queued: #{inspect(reason)}")
    :ok
  end
end
