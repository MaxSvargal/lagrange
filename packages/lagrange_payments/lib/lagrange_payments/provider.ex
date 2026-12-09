defmodule LagrangePayments.Provider do
  @moduledoc "Deprecated: `PaymentProviders.Provider`, kept until 2027-03-01."
  @moduledoc tier: :public

  @type charge() :: PaymentProviders.Provider.charge()

  @type money() :: PaymentProviders.Provider.money()

  @type order() :: PaymentProviders.Provider.order()

  @type payment() :: PaymentProviders.Provider.payment()

  @type status() :: PaymentProviders.Provider.status()

  @deprecated "Use PaymentProviders.Provider. Removed after 2027-03-01."
  defdelegate all(), to: PaymentProviders.Provider

  @deprecated "Use PaymentProviders.Provider. Removed after 2027-03-01."
  defdelegate asks_email?(arg1), to: PaymentProviders.Provider

  @deprecated "Use PaymentProviders.Provider. Removed after 2027-03-01."
  defdelegate features(arg1), to: PaymentProviders.Provider

  @deprecated "Use PaymentProviders.Provider. Removed after 2027-03-01."
  defdelegate fetch(arg1), to: PaymentProviders.Provider

  @deprecated "Use PaymentProviders.Provider. Removed after 2027-03-01."
  defdelegate key(arg1), to: PaymentProviders.Provider

  @deprecated "Use PaymentProviders.Provider. Removed after 2027-03-01."
  defdelegate listed(), to: PaymentProviders.Provider

  @deprecated "Use PaymentProviders.Provider. Removed after 2027-03-01."
  defdelegate listed(arg1), to: PaymentProviders.Provider

  @deprecated "Use PaymentProviders.Provider. Removed after 2027-03-01."
  defdelegate mode(arg1), to: PaymentProviders.Provider

  @deprecated "Use PaymentProviders.Provider. Removed after 2027-03-01."
  defdelegate mode(arg1, arg2), to: PaymentProviders.Provider

  @deprecated "Use PaymentProviders.Provider. Removed after 2027-03-01."
  defdelegate notifies?(arg1), to: PaymentProviders.Provider

  @deprecated "Use PaymentProviders.Provider. Removed after 2027-03-01."
  defdelegate offered(arg1), to: PaymentProviders.Provider

  @deprecated "Use PaymentProviders.Provider. Removed after 2027-03-01."
  defdelegate offered(arg1, arg2), to: PaymentProviders.Provider

  @deprecated "Use PaymentProviders.Provider. Removed after 2027-03-01."
  defdelegate recurring(arg1), to: PaymentProviders.Provider

  @deprecated "Use PaymentProviders.Provider. Removed after 2027-03-01."
  defdelegate recurring(arg1, arg2), to: PaymentProviders.Provider

  @deprecated "Use PaymentProviders.Provider. Removed after 2027-03-01."
  defdelegate recurring?(arg1), to: PaymentProviders.Provider

  @deprecated "Use PaymentProviders.Provider. Removed after 2027-03-01."
  defdelegate refund_key(arg1, arg2), to: PaymentProviders.Provider

  @deprecated "Use PaymentProviders.Provider. Removed after 2027-03-01."
  defdelegate takes?(arg1, arg2), to: PaymentProviders.Provider

  @callback id() :: String.t()
  @callback name() :: String.t()
  @callback configured?() :: boolean()
  @callback mode() :: :test | :live
  @callback currencies() :: [String.t()] | :any
  @callback start(order(), return_url :: String.t(), key :: String.t()) ::
              {:ok, %{ref: String.t(), redirect: String.t()}} | {:error, term()}
  @callback notification(
              raw_body :: binary(),
              headers :: [{String.t(), String.t()}],
              :inet.ip_address()
            ) ::
              {:ok, String.t()} | :ignore | {:error, :unverified}
  @callback refused_status() :: 200 | 400
  @callback payment(ref :: String.t()) :: {:ok, payment()} | {:error, term()}
  @callback refund(ref :: String.t(), money(), key :: String.t()) ::
              {:ok, String.t()} | {:error, term()}
  @callback refund_status(refund_ref :: String.t()) ::
              {:ok, :pending | :succeeded | :canceled} | {:error, term()}
  @callback secrets() :: [String.t()]
  @callback hosts() :: [String.t()]
  @callback start(order(), return_url :: String.t(), key :: String.t(), [
              {:save_method, boolean()}
            ]) ::
              {:ok, %{ref: String.t(), redirect: String.t()}} | {:error, term()}
  @callback charge(method :: String.t(), charge(), key :: String.t()) ::
              {:ok, String.t()}
              | {:requires_action, String.t() | nil, String.t() | nil}
              | {:declined, String.t()}
              | {:error, term()}

  @callback recurring?() :: boolean()
  @callback notifies?() :: boolean()
  @callback credential_fields() :: [atom()]
  @callback config(credentials :: map()) :: keyword()

  @optional_callbacks start: 4,
                      charge: 3,
                      recurring?: 0,
                      notifies?: 0,
                      credential_fields: 0,
                      config: 1
end
