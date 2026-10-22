defmodule Axonn.Billing.Workers.ProcessEvent do
  @moduledoc """
  Processes one stored provider event.

  A subscription event resolves the customer to a tenant and the price to a
  plan, then applies the state to the mirror. An event naming no
  subscription, or one for an organization that no longer exists
  (`billing/FR-017`), is `:ignored`. A failure is recorded on the event and Oban
  retries; an operator can also retry it from the admin.

  Unique on the event while waiting or running, so it never runs twice at
  once. Retryable jobs are excluded so an operator's retry runs now;
  applying an event twice changes nothing.
  """
  use Oban.Worker,
    queue: :billing_events,
    unique: [
      keys: [:event_id],
      period: :infinity,
      states: [:available, :scheduled, :executing]
    ]

  require Ash.Query

  alias Axonn.Billing
  alias Axonn.Billing.ProviderEvent

  @spec enqueue(Ash.UUID.t()) :: {:ok, Oban.Job.t()} | {:error, term()}
  def enqueue(event_id), do: %{"event_id" => event_id} |> new() |> Oban.insert()

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"event_id" => id}}) do
    case Ash.get(ProviderEvent, id, authorize?: false) do
      {:ok, %{outcome: outcome}} when outcome in [:processed, :ignored] ->
        :ok

      {:ok, event} ->
        case process(event) do
          {:ok, outcome, tenant_id} ->
            settle(event, %{outcome: outcome, error: nil, tenant_id: tenant_id})

          {:error, reason, tenant_id} ->
            {:ok, _} = settle(event, %{outcome: :failed, error: reason, tenant_id: tenant_id})
            {:error, reason}
        end

      {:error, _not_found} ->
        {:cancel, :event_not_found}
    end
  end

  defp settle(event, attrs) do
    event
    |> Ash.Changeset.for_update(:settle, attrs, authorize?: false)
    |> Ash.update()
    |> case do
      {:ok, event} -> {:ok, event}
      {:error, error} -> {:error, Exception.message(Ash.Error.to_error_class(error))}
    end
  end

  defp process(%{payload: %{"subscription" => nil}}), do: {:ok, :ignored, nil}

  defp process(%{provider: provider, payload: payload} = event) do
    subscription = payload["subscription"]

    with {:ok, account} <- account(provider, payload["customer_ref"]),
         :ok <- tenant_exists(account),
         {:ok, plan} <- plan(provider, subscription["price"], account),
         {:ok, status} <- status(subscription["status"], account),
         {:ok, from, _} <- DateTime.from_iso8601(subscription["current_period_start"]),
         {:ok, to, _} <- DateTime.from_iso8601(subscription["current_period_end"]) do
      state = %{
        status: status,
        plan_id: plan.id,
        current_period_start: from,
        current_period_end: to
      }

      Billing.Subscription
      |> Ash.Changeset.for_create(
        :apply_provider_state,
        Map.merge(state, %{
          tenant_id: account.tenant_id,
          provider: provider,
          subscription_ref: subscription["ref"],
          provider_updated_at: event.occurred_at
        }),
        tenant: account.tenant_id,
        authorize?: false
      )
      |> Ash.create()
      |> case do
        {:ok, row} ->
          if tied?(row, event, state),
            do: reconcile(row, account),
            else: {:ok, :processed, account.tenant_id}

        {:error, error} ->
          {:error, Exception.message(Ash.Error.to_error_class(error)), account.tenant_id}
      end
    else
      {:ignored, tenant_id} -> {:ok, :ignored, tenant_id}
      {:error, reason, tenant_id} -> {:error, reason, tenant_id}
      _malformed -> {:error, "the event's subscription is malformed", nil}
    end
  end

  defp tied?(row, event, state) do
    is_nil(row.converted_at) and
      DateTime.compare(row.provider_updated_at, event.occurred_at) == :eq and
      not same_state?(row, state)
  end

  defp same_state?(row, state) do
    row.status == state.status and row.plan_id == state.plan_id and
      DateTime.compare(row.current_period_start, state.current_period_start) == :eq and
      DateTime.compare(row.current_period_end, state.current_period_end) == :eq
  end

  defp reconcile(row, account) do
    tenant_id = account.tenant_id

    with {:ok, state} <- read_state(row, account),
         {:ok, _row} <-
           row
           |> Ash.Changeset.for_update(:reconcile, state, tenant: tenant_id, authorize?: false)
           |> Ash.update() do
      {:ok, :processed, tenant_id}
    else
      {:error, reason, tenant_id} ->
        {:error, reason, tenant_id}

      {:error, error} ->
        {:error, Exception.message(Ash.Error.to_error_class(error)), tenant_id}
    end
  end

  defp read_state(row, account) do
    with provider when not is_nil(provider) <- Billing.provider(),
         {:ok, answer} <- provider.fetch_subscription(row.subscription_ref),
         {:ok, plan} <- plan(row.provider, answer[:price], account),
         {:ok, status} <- status(answer[:status], account),
         %DateTime{} = from <- answer[:current_period_start],
         %DateTime{} = to <- answer[:current_period_end] do
      {:ok,
       %{status: status, plan_id: plan.id, current_period_start: from, current_period_end: to}}
    else
      nil ->
        {:error, "billing is off, so the provider cannot be read", account.tenant_id}

      {:error, reason, tenant_id} ->
        {:error, reason, tenant_id}

      {:error, reason} ->
        {:error, "the provider's subscription could not be read: #{inspect(reason)}",
         account.tenant_id}

      _malformed ->
        {:error, "the provider's subscription is malformed", account.tenant_id}
    end
  end

  defp account(provider, customer_ref) do
    Billing.BillingAccount
    |> Ash.Query.filter(provider == ^provider and customer_ref == ^(customer_ref || ""))
    |> Ash.read_one(authorize?: false)
    |> case do
      {:ok, nil} -> {:error, "no billing account has customer #{customer_ref}", nil}
      {:ok, account} -> {:ok, account}
      {:error, error} -> {:error, Exception.message(Ash.Error.to_error_class(error)), nil}
    end
  end

  defp tenant_exists(account) do
    case Axonn.Tenancy.get_tenant(account.tenant_id, authorize?: false) do
      {:ok, _tenant} -> :ok
      {:error, _gone} -> {:ignored, account.tenant_id}
    end
  end

  defp plan(provider, price, account) do
    Billing.Plan
    |> Ash.Query.filter(
      fragment("(? -> ? ->> 'price') = ?", provider_refs, ^provider, ^(price || ""))
    )
    |> Ash.read_one(authorize?: false)
    |> case do
      {:ok, nil} ->
        {:error, "no plan carries the price #{price}", account.tenant_id}

      {:ok, plan} ->
        {:ok, plan}

      {:error, error} ->
        {:error, Exception.message(Ash.Error.to_error_class(error)), account.tenant_id}
    end
  end

  defp status(status, account) do
    case Enum.find(Billing.Subscription.statuses(), &(to_string(&1) == status)) do
      nil -> {:error, "unknown subscription status #{inspect(status)}", account.tenant_id}
      status -> {:ok, status}
    end
  end
end
