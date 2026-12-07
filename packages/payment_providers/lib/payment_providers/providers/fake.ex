defmodule PaymentProviders.Providers.Fake do
  @moduledoc """
  A provider that takes no money: its
  payment page is the application's own `/payments/fake/:ref`, where the
  visitor pays or cancels. Offered only when
  `config :payment_providers, fake: true` and no real provider is configured;
  unconfigured, it reports no payment, so nothing is paid through it.
  Payments live in memory for the life of the node.

  A payment started with `save_method: true` saves a payment method when
  paid, which `charge/3` charges off-session. An
  idempotency key is remembered for 24 hours of its own clock, `now/0`, as
  Stripe remembers one. `fail_next/1` and `next_charges/2` make the next
  charges fail the ways real ones do.
  """
  @moduledoc tier: :public

  @behaviour PaymentProviders.Provider

  alias PaymentProviders.Clock
  alias PaymentProviders.Money

  @table __MODULE__
  @key_seconds 24 * 3600

  @impl true
  def id, do: "fake"

  @impl true
  def name, do: "Test payment"

  @impl true
  def configured?, do: PaymentProviders.Config.get_env(:fake) in [true, "true"]

  @impl true
  def mode, do: :test

  @impl true
  def currencies, do: :any

  @impl true
  def refused_status, do: 400

  @impl true
  def secrets, do: []

  @impl true
  def hosts, do: []

  @impl true
  def start(order, return_url, key), do: start(order, return_url, key, [])

  @impl true
  def start(order, return_url, key, opts) do
    if configured?() do
      payment =
        case lookup({:key, key}) do
          ref when is_binary(ref) ->
            lookup({:payment, ref})

          nil ->
            ref = "fake_" <> unique()

            payment = %{
              ref: ref,
              order_id: to_string(order.id),
              amount: order.total_cents,
              currency: Money.normalize(order.currency),
              status: :pending,
              return_url: return_url,
              save_method: Keyword.get(opts, :save_method, false)
            }

            :ets.insert(table(), [{{:payment, ref}, payment}, {{:key, key}, ref}])
            payment
        end

      {:ok, %{ref: payment.ref, redirect: "/payments/fake/" <> payment.ref}}
    else
      {:error, :not_set_up}
    end
  end

  @impl true
  def notification(_raw_body, _headers, _ip), do: :ignore

  @impl true
  def notifies?, do: false

  @impl true
  def payment(ref) do
    with true <- configured?(),
         false <- take_failure(:payment),
         %{} = payment <- lookup({:payment, ref}) do
      {:ok,
       payment
       |> Map.take([:status, :amount, :currency, :order_id, :method])
       |> Map.reject(fn {key, value} -> key == :method and is_nil(value) end)}
    else
      true -> {:error, :timeout}
      false -> {:error, :not_set_up}
      nil -> {:error, :not_found}
    end
  end

  @impl true
  def charge(method, %{amount: amount, currency: currency} = charge, key) do
    cond do
      not configured?() ->
        {:error, :not_set_up}

      remembered = remembered(key) ->
        answer(remembered)

      lookup({:method, method}) == nil ->
        {:declined, "unknown payment method"}

      true ->
        ref = "fake_ch_" <> unique()
        status = take_outcome()

        payment = %{
          ref: ref,
          order_id: Map.get(charge, :reference),
          amount: amount,
          currency: Money.normalize(currency),
          status: payment_status(status),
          return_url: "/billing",
          method: method,
          save_method: false
        }

        result =
          case status do
            :succeeded -> {:ok, ref}
            :declined -> {:declined, "card_declined"}
            :requires_action -> {:requires_action, ref, "/payments/fake/" <> ref}
          end

        taken = %{
          ref: ref,
          method: method,
          amount: amount,
          currency: payment.currency,
          status: status,
          key: key,
          at: now(),
          return_url: Map.get(charge, :return_url)
        }

        :ets.insert(table(), [
          {{:payment, ref}, payment},
          {{:charge_key, key}, {result, now()}},
          {:charges, charges() ++ [taken]}
        ])

        answer(result)
    end
  end

  defp remembered(key) do
    case lookup({:charge_key, key}) do
      {result, at} -> if DateTime.diff(now(), at) < @key_seconds, do: result
      nil -> nil
    end
  end

  defp answer(result), do: if(take_failure(:charge), do: {:error, :timeout}, else: result)

  defp payment_status(:succeeded), do: :succeeded
  defp payment_status(:declined), do: :canceled
  defp payment_status(:requires_action), do: :pending

  @doc "Every off-session charge taken, oldest first."
  @spec charges() :: [map()]
  def charges, do: lookup(:charges) || []

  @doc """
  Makes the next `:charge` go through with its answer lost, or the next
  `:payment` lookup fail, as a timeout does.
  """
  @spec fail_next(:charge | :payment) :: :ok
  def fail_next(what) when what in [:charge, :payment] do
    :ets.insert(table(), {{:fail, what}, true})
    :ok
  end

  @doc "Makes the next `n` charges come back `:declined` or `:requires_action`."
  @spec next_charges(:declined | :requires_action, pos_integer()) :: :ok
  def next_charges(outcome, n) when outcome in [:declined, :requires_action] and n > 0 do
    :ets.insert(table(), {:outcomes, (lookup(:outcomes) || []) ++ List.duplicate(outcome, n)})
    :ok
  end

  defp take_failure(what) do
    case :ets.take(table(), {:fail, what}) do
      [{_key, true}] -> true
      [] -> false
    end
  end

  defp take_outcome do
    case lookup(:outcomes) do
      [outcome | rest] ->
        :ets.insert(table(), {:outcomes, rest})
        outcome

      _none ->
        :succeeded
    end
  end

  @doc "Payment `ref` with the page it returns to, while the fake is configured."
  @spec get(String.t()) :: {:ok, map()} | :error
  def get(ref) do
    case configured?() && lookup({:payment, ref}) do
      %{} = payment -> {:ok, payment}
      _none -> :error
    end
  end

  @doc "Pays payment `ref`, as the visitor does on its page. A canceled payment stays canceled."
  @spec pay(String.t()) :: {:ok, map()} | :error
  def pay(ref), do: settle(ref, :succeeded)

  @doc "Cancels payment `ref`. A paid payment stays paid."
  @spec cancel(String.t()) :: {:ok, map()} | :error
  def cancel(ref), do: settle(ref, :canceled)

  defp settle(ref, status) do
    case get(ref) do
      {:ok, %{status: :pending} = payment} ->
        payment = %{payment | status: status} |> with_method(status)
        :ets.insert(table(), [{{:payment, ref}, payment}] ++ method_row(payment))
        {:ok, payment}

      other ->
        other
    end
  end

  defp with_method(%{save_method: true} = payment, :succeeded),
    do: Map.put(payment, :method, "fake_pm_" <> unique())

  defp with_method(payment, _status), do: payment

  defp method_row(%{save_method: true, method: method}) when is_binary(method),
    do: [{{:method, method}, true}]

  defp method_row(_payment), do: []

  @impl true
  def refund(ref, %{amount: amount}, key) do
    case {get(ref), lookup({:refund_key, key})} do
      {_payment, refund} when is_binary(refund) ->
        {:ok, refund}

      {{:ok, %{status: :succeeded}}, nil} ->
        refund = "fake_refund_" <> unique()
        :ets.insert(table(), [{{:refund, refund}, amount}, {{:refund_key, key}, refund}])
        {:ok, refund}

      {_unpaid, nil} ->
        {:error, :not_paid}
    end
  end

  @impl true
  def refund_status(refund) do
    if lookup({:refund, refund}), do: {:ok, :succeeded}, else: {:error, :not_found}
  end

  @doc "Forgets every payment and refund. The clock stays where it is."
  @spec reset() :: :ok
  def reset do
    :ets.select_delete(table(), [{{:"$1", :_}, [{:"=/=", :"$1", :clock_offset}], [true]}])
    :ok
  end

  @doc """
  Now, as renewals through the fake see it: the system's UTC time, which
  only a preview with the fake alone configured may move ahead, so a month
  of renewals can be seen in minutes.
  """
  @spec now() :: DateTime.t()
  def now, do: Clock.now(offset: clock_offset())

  @doc "How far ahead of the system the fake's clock is, in seconds."
  @spec clock_offset() :: integer()
  def clock_offset, do: if(movable?(), do: lookup(:clock_offset) || 0, else: 0)

  @doc "Whether the clock may move: the fake provider is configured and no real one is."
  @spec movable?() :: boolean()
  def movable?,
    do: configured?() and not Enum.any?(PaymentProviders.Provider.listed(), & &1.configured?())

  @doc "Moves the clock `seconds` ahead, while `movable?/0`."
  @spec travel(pos_integer()) :: {:ok, DateTime.t()} | {:error, :not_fake}
  def travel(seconds) when is_integer(seconds) and seconds > 0 do
    if movable?() do
      :ets.insert(table(), {:clock_offset, clock_offset() + seconds})
      {:ok, now()}
    else
      {:error, :not_fake}
    end
  end

  @doc "Puts the clock back to the system's time."
  @spec reset_clock() :: :ok
  def reset_clock do
    :ets.delete(table(), :clock_offset)
    :ok
  end

  defp lookup(key) do
    case :ets.lookup(table(), key) do
      [{^key, value}] -> value
      [] -> nil
    end
  end

  defp unique, do: Base.encode16(:crypto.strong_rand_bytes(8), case: :lower)

  defp table do
    if :ets.whereis(@table) == :undefined do
      parent = self()

      spawn(fn ->
        try do
          :ets.new(@table, [:named_table, :public, :set])
        rescue
          ArgumentError -> :already_there
        end

        send(parent, {@table, :ready})
        Process.sleep(:infinity)
      end)

      receive do
        {@table, :ready} -> :ok
      after
        1_000 -> :ok
      end
    end

    @table
  end
end
