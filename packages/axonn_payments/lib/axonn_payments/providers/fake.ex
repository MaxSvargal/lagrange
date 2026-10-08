defmodule AxonnPayments.Providers.Fake do
  @moduledoc """
  A provider that takes no money (`design/FR-334/S5`, design D7): its
  payment page is the application's own `/payments/fake/:ref`, where the
  visitor pays or cancels. Offered only when
  `config :axonn_payments, fake: true` and no real provider is configured;
  unconfigured, it reports no payment, so nothing is paid through it.
  Payments live in memory for the life of the node.
  """

  @behaviour AxonnPayments.Provider

  alias AxonnPayments.Money

  @table __MODULE__

  @impl true
  def id, do: "fake"

  @impl true
  def name, do: "Test payment"

  @impl true
  def configured?, do: Application.get_env(:axonn_payments, :fake) in [true, "true"]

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
  def start(order, return_url, key) do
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
              return_url: return_url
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
  def payment(ref) do
    with true <- configured?(),
         %{} = payment <- lookup({:payment, ref}) do
      {:ok, Map.take(payment, [:status, :amount, :currency, :order_id])}
    else
      false -> {:error, :not_set_up}
      nil -> {:error, :not_found}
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
        payment = %{payment | status: status}
        :ets.insert(table(), {{:payment, ref}, payment})
        {:ok, payment}

      other ->
        other
    end
  end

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

  @doc "Forgets every payment and refund."
  @spec reset() :: :ok
  def reset do
    :ets.delete_all_objects(table())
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
