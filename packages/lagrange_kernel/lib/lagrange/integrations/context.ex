defmodule Lagrange.Integrations.Context do
  @moduledoc """
  What a provider adapter gets for one call (`platform/FR-292`): the
  connection's tenant, id, provider and settings, its revealed credentials
  as `secrets`, and `reference`, a stable client id for the message, the
  same on every attempt, `nil` for `check/1`. A provider that can SHOULD
  send `reference` to its service as the client message id.
  """
  @moduledoc tier: :public

  @derive {Inspect, except: [:secrets]}
  @enforce_keys [:tenant_id, :connection_id, :provider]
  defstruct [
    :tenant_id,
    :connection_id,
    :provider,
    :adapter,
    :reference,
    settings: %{},
    secrets: %{}
  ]

  @type t :: %__MODULE__{
          tenant_id: Ash.UUID.t(),
          connection_id: Ash.UUID.t(),
          provider: atom(),
          adapter: module() | nil,
          settings: map(),
          secrets: map(),
          reference: String.t() | nil
        }

  @doc """
  Makes one outside call for `context`'s connection through
  `Lagrange.Http.request/3`, as `operation`, logged with the connection,
  the message's reference and the credentials masked (`platform/FR-292`,
  `platform/FR-284`). The release's
  `config :lagrange_kernel, Lagrange.Integrations, req_options:` are merged
  under `req_options`.
  """
  @spec request(t(), atom(), keyword()) ::
          {:ok, Lagrange.Http.response()} | {:error, Lagrange.Http.error()}
  def request(%__MODULE__{} = context, operation, req_options) when is_atom(operation) do
    configured =
      :lagrange_kernel
      |> Lagrange.Config.get_env(Lagrange.Integrations, [])
      |> Keyword.get(:req_options, [])

    log = %{
      tenant_id: context.tenant_id,
      connection_id: context.connection_id,
      message_ref: context.reference,
      operation: operation,
      secrets: for({_field, value} <- context.secrets, is_binary(value), do: value),
      keys: sensitive_keys(context.adapter)
    }

    Lagrange.Http.request(
      context.provider,
      Keyword.merge(configured, req_options),
      log: log
    )
  end

  defp sensitive_keys(nil), do: []

  defp sensitive_keys(adapter) do
    if Code.ensure_loaded?(adapter) and function_exported?(adapter, :sensitive_keys, 0),
      do: adapter.sensitive_keys(),
      else: []
  end
end
