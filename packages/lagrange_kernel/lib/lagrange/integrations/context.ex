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
  `Lagrange.Http.request/3`, as `operation`. The release's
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

    Lagrange.Http.request(context.provider, Keyword.merge(configured, req_options))
  end
end
