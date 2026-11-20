defmodule Lagrange.Integrations.Provider do
  @moduledoc """
  An outside provider's adapter (`platform/FR-295`). It receives a
  `Lagrange.Integrations.Context`, never the connection: the settings, the
  revealed credentials and the message's stable reference, and makes its
  calls through `Lagrange.Integrations.Context.request/3`, which logs them
  masked.

  `check/1` proves the settings and credentials work; `deliver/2` sends one
  message of the provider's direction. The optional `lookup/2` asks what
  became of a sent message, by its reference when the provider's answer was
  lost; `:unknown` means the provider has no record of it.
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

  @optional_callbacks sensitive_keys: 0, lookup: 2
end
