defmodule Axonn.Billing.Payments do
  @moduledoc """
  Platform billing's payments through `AxonnPayments.Provider`
  (`billing/FR-001`): a hosted checkout that saves a payment method, a
  charge of a saved method, a payment read, a refund and the provider's
  notification. Amounts are minor units; nothing here marks anything paid
  except through `AxonnPayments.Notification`, from the fetched payment.

  The provider is `config :axonn, Axonn.Billing.Payments, provider:` when
  set, else the product declaration's `payments` when it is a payments
  provider, else the first one the package offers in the release's currency.
  """
  @moduledoc tier: :internal

  alias AxonnPayments.Provider

  @doc "The release's payments provider, or nil when none is set up."
  @spec provider(map()) :: module() | nil
  def provider(identity \\ Axonn.Product.Declaration.identity()) do
    case Keyword.fetch(Axonn.Config.get_env(:axonn, __MODULE__, []), :provider) do
      {:ok, provider} ->
        provider

      :error ->
        if payments_provider?(identity.payments),
          do: identity.payments,
          else: identity |> Axonn.Billing.currency() |> Provider.offered() |> List.first()
    end
  end

  defp payments_provider?(module) when is_atom(module) and not is_nil(module) do
    Code.ensure_loaded?(module) and
      Provider in List.flatten(Keyword.get_values(module.module_info(:attributes), :behaviour))
  end

  defp payments_provider?(_module), do: false

  @doc """
  Starts the provider's hosted checkout for `order`
  (`t:AxonnPayments.Provider.order/0`), returning to `return_url`. With
  `save_method: true` (the default) the payment saves a method later charges
  use; a provider that cannot save one is refused with `:not_recurring`.
  """
  @spec checkout(map(), String.t(), keyword()) ::
          {:ok, %{ref: String.t(), redirect: String.t()}} | {:error, term()}
  def checkout(order, return_url, opts \\ []) do
    save? = Keyword.get(opts, :save_method, true)

    with {:ok, provider} <- configured(opts) do
      cond do
        save? and Provider.recurring?(provider) ->
          provider.start(order, return_url, Provider.key(order), save_method: true)

        save? ->
          {:error, :not_recurring}

        true ->
          provider.start(order, return_url, Provider.key(order))
      end
    end
  end

  @doc "Charges saved `method` off-session under idempotency key `key`."
  @spec charge(String.t(), Provider.charge(), String.t(), keyword()) ::
          {:ok, String.t()}
          | {:requires_action, String.t() | nil, String.t() | nil}
          | {:declined, String.t()}
          | {:error, term()}
  def charge(method, charge, key, opts \\ []) do
    with {:ok, provider} <- configured(opts) do
      if Provider.recurring?(provider),
        do: provider.charge(method, charge, key),
        else: {:error, :not_recurring}
    end
  end

  @doc "The payment `ref` as the provider reports it."
  @spec payment(String.t(), keyword()) :: {:ok, Provider.payment()} | {:error, term()}
  def payment(ref, opts \\ []) do
    with {:ok, provider} <- configured(opts), do: provider.payment(ref)
  end

  @doc "Refunds `money` of payment `ref` under idempotency key `key`."
  @spec refund(String.t(), Provider.money(), String.t(), keyword()) ::
          {:ok, String.t()} | {:error, term()}
  def refund(ref, money, key, opts \\ []) do
    with {:ok, provider} <- configured(opts), do: provider.refund(ref, money, key)
  end

  @doc """
  Handles the provider's notification request through
  `AxonnPayments.Notification.handle/3`: `{status, outcome}`.
  """
  @spec notification(Plug.Conn.t(), AxonnPayments.Notification.orders(), keyword()) ::
          {Plug.Conn.status(), term()}
  def notification(conn, orders, opts \\ []) do
    case configured(opts) do
      {:ok, provider} -> AxonnPayments.Notification.handle(provider, conn, orders)
      {:error, :payments_disabled} -> {404, {:error, :payments_disabled}}
    end
  end

  @doc "Fetches payment `ref` and marks its order paid when it succeeded for the order's amount."
  @spec confirm(String.t(), AxonnPayments.Notification.orders(), keyword()) ::
          {:ok, AxonnPayments.Notification.outcome()} | {:error, term()}
  def confirm(ref, orders, opts \\ []) do
    with {:ok, provider} <- configured(opts),
         do: AxonnPayments.Notification.confirm(provider, ref, orders)
  end

  defp configured(opts) do
    case Keyword.get_lazy(opts, :provider, fn -> provider() end) do
      nil -> {:error, :payments_disabled}
      provider -> {:ok, provider}
    end
  end
end
