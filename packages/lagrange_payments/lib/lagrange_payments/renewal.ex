defmodule LagrangePayments.Renewal do
  @moduledoc """
  One charge per period, by construction (`design/FR-340`, design D3).

  A charge is a map with `id`, `subscription_id`, `period_start`,
  `attempt`, `method`, `amount`, `currency`, `ref` and, optionally,
  `description`, the subscriber's `email` for a receipt and the
  `return_url` a provider's own payment page sends them back to. `step/3` charges it
  with a key derived from its period and attempt, unless it already has a
  provider `ref`, records the `ref` through `record` before asking the
  provider how it went, and answers what the provider says:

    * `{:paid, charge}` when the payment succeeded for its amount;
    * `{:pending, charge}` while the provider has no answer yet;
    * `{:declined, charge, reason}`;
    * `{:mismatch, charge, payment}` when the provider took a payment that
      is not for the charge's amount and currency: logged, never paid and
      never charged again, so a person settles it;
    * `{:requires_action, charge, url}` when the customer must confirm it;
    * `{:error, reason}` when the provider could not be reached, which
      changes nothing, so the next run asks again with the same key.

  A charge whose answer was lost is charged again with the same key, and the
  provider answers with the payment it already took.
  """

  require Logger

  alias LagrangePayments.Money

  @day 86_400
  @grace_days 7

  @type charge :: %{
          required(:id) => term(),
          required(:subscription_id) => term(),
          required(:period_start) => DateTime.t(),
          required(:attempt) => pos_integer(),
          required(:method) => String.t() | nil,
          required(:amount) => pos_integer(),
          required(:currency) => String.t(),
          required(:ref) => String.t() | nil,
          optional(:description) => String.t(),
          optional(:email) => String.t() | nil,
          optional(:return_url) => String.t() | nil
        }
  @type outcome ::
          {:paid, charge()}
          | {:pending, charge()}
          | {:declined, charge(), String.t()}
          | {:mismatch, charge(), map()}
          | {:requires_action, charge(), String.t() | nil}
          | {:error, term()}

  @doc "The idempotency key of a charge's attempt."
  @spec key(term(), DateTime.t(), pos_integer()) :: String.t()
  def key(subscription_id, %DateTime{} = period_start, attempt),
    do: "sub-#{subscription_id}-#{DateTime.to_unix(period_start)}-#{attempt}"

  @doc """
  Charges `charge` through `provider` once, or confirms the charge it
  already made. `record.(charge, changes)` stores `changes` (`ref`, and
  `status: :requires_action` with its `url`) and answers
  `{:ok, charge}`.
  """
  @spec step(module(), charge(), (charge(), map() -> {:ok, charge()} | {:error, term()})) ::
          outcome()
  def step(provider, %{ref: ref} = charge, _record) when is_binary(ref),
    do: confirm(provider, charge)

  def step(provider, %{method: method} = charge, record) when is_binary(method) do
    request = %{
      amount: charge.amount,
      currency: charge.currency,
      description: Map.get(charge, :description) || "Subscription",
      reference: to_string(charge.id),
      email: Map.get(charge, :email),
      return_url: Map.get(charge, :return_url)
    }

    case provider.charge(
           method,
           request,
           key(charge.subscription_id, charge.period_start, charge.attempt)
         ) do
      {:ok, ref} ->
        with {:ok, charge} <- record.(charge, %{ref: ref}), do: confirm(provider, charge)

      {:requires_action, ref, url} ->
        with {:ok, charge} <- record.(charge, %{ref: ref, status: :requires_action}),
             do: {:requires_action, charge, url}

      {:declined, reason} ->
        {:declined, charge, reason}

      {:error, reason} ->
        {:error, reason}
    end
  end

  def step(_provider, charge, _record), do: {:declined, charge, "no payment method"}

  @doc "Asks `provider` how `charge`'s payment went."
  @spec confirm(module(), charge()) :: outcome()
  def confirm(provider, %{ref: ref} = charge) when is_binary(ref) do
    case provider.payment(ref) do
      {:ok, %{status: :succeeded} = payment} ->
        if paid_in_full?(payment, charge) do
          {:paid, charge}
        else
          Logger.error(
            "charge #{charge.id} (#{ref}) was paid #{inspect(payment[:amount])} #{inspect(payment[:currency])}, " <>
              "not #{charge.amount} #{charge.currency}; it is kept pending and not charged again"
          )

          {:mismatch, charge, payment}
        end

      {:ok, %{status: :canceled}} ->
        {:declined, charge, "declined"}

      {:ok, %{status: _waiting}} ->
        {:pending, charge}

      {:error, reason} ->
        {:error, reason}
    end
  end

  @doc "Whether `payment` is for exactly `charge`'s amount and currency."
  @spec paid_in_full?(map(), charge()) :: boolean()
  def paid_in_full?(%{amount: amount, currency: currency}, charge)
      when is_integer(amount) and is_binary(currency),
      do:
        amount == charge.amount and Money.normalize(currency) == Money.normalize(charge.currency)

  def paid_in_full?(_payment, _charge), do: false

  @doc """
  When to try again after the `failures`th failed attempt at `at`: one day
  later, then three, then not before the subscription lapses.
  """
  @spec retry_at(pos_integer(), DateTime.t(), DateTime.t()) :: DateTime.t()
  def retry_at(failures, %DateTime{} = at, %DateTime{} = period_end) do
    lapse = lapses_at(period_end)

    retry =
      case failures do
        1 -> DateTime.add(at, @day, :second)
        2 -> DateTime.add(at, 3 * @day, :second)
        _more -> lapse
      end

    if DateTime.compare(retry, lapse) == :gt, do: lapse, else: retry
  end

  @doc "When a subscription unpaid since its period ended at `period_end` lapses."
  @spec lapses_at(DateTime.t()) :: DateTime.t()
  def lapses_at(%DateTime{} = period_end),
    do: DateTime.add(period_end, @grace_days * @day, :second)
end
