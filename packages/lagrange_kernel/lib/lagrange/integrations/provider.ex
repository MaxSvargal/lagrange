defmodule Lagrange.Integrations.Provider do
  @moduledoc """
  An outside provider's adapter (`platform/FR-295`). It receives a
  `Lagrange.Integrations.Context`, never the connection: the settings, the
  revealed credentials and the message's stable reference, and makes its
  calls through `Lagrange.Integrations.Context.request/3`, which logs them
  masked.

  `check/1` proves the settings and credentials work; `deliver/2` sends one
  message of the provider's direction, and is required only of a provider
  of a delivered direction: a provider of a direction used by call
  (`:payments`, `:sign_in`) is handed its context by
  `Lagrange.Integrations.use/4` (`platform/FR-362`). The optional `lookup/2`
  asks what became of a sent message, by its reference when the provider's
  answer was lost; `:unknown` means the provider has no record of it.

  The optional `features/0` and `currencies/0` state what the provider can
  do, as `:one_time`, `:recurring`, `:refund`, `:receipt` or
  `:verified_email`, and the currencies it takes or `:any`; a product asks
  `Lagrange.Integrations.missing/2` which providers would meet a need
  (`platform/FR-363`). The optional `callback/3` answers the provider's
  callback to one connection, verified and fetched again with that
  connection's credentials (`platform/FR-364`).
  """
  @moduledoc tier: :extension

  alias Lagrange.Integrations.{Context, Failure, Receipt, Sent}

  @doc "The settings a connection to this provider takes, as a `Spark.Options` schema."
  @callback settings_schema() :: keyword()
  @doc "The credential fields a connection to this provider stores encrypted."
  @callback secret_fields() :: [atom()]
  @doc "Keys of request and answer bodies to mask besides the credentials' values."
  @callback sensitive_keys() :: [String.t()]
  @callback check(Context.t()) :: :ok | {:error, Failure.t()}
  @callback deliver(Context.t(), message :: map()) :: {:ok, Receipt.t()} | {:error, Failure.t()}
  @callback lookup(Context.t(), Sent.t()) :: {:ok, Receipt.t()} | :unknown | {:error, Failure.t()}
  @doc "What the provider can do."
  @callback features() :: [atom()]
  @doc "The currencies the provider takes, upper-case ISO codes, or `:any`."
  @callback currencies() :: [String.t()] | :any
  @doc "Answers a callback to the connection: the HTTP status and the outcome."
  @callback callback(Context.t(), Plug.Conn.t(), handler :: term()) ::
              {Plug.Conn.status(), term()}

  @optional_callbacks sensitive_keys: 0,
                      lookup: 2,
                      deliver: 2,
                      features: 0,
                      currencies: 0,
                      callback: 3
end
