defmodule Lagrange.Webhooks do
  @moduledoc """
  Signed outbound webhooks and verified inbound ones (`webhooks/FR-001` to
  `webhooks/FR-004`): a tenant's endpoints, one delivery per event and
  endpoint, and the receipt that makes an inbound event process once.
  """
  @moduledoc tier: :public
  use Lagrange.Domain,
    ash: [otp_app: :lagrange_kernel],
    boundary: [
      deps: [Lagrange.Accounts, Lagrange.Http, Lagrange.Product],
      dirty_xrefs: [Lagrange.Accounts.IdentityMail]
    ]

  alias Lagrange.Webhooks.Delivery
  alias Lagrange.Webhooks.Endpoint

  resources do
    resource Endpoint do
      define(:register_endpoint, action: :register, args: [:url, :event_types])
      define(:list_endpoints, action: :read)
      define(:get_endpoint, action: :read, get_by: [:id])
      define(:update_endpoint, action: :update)
      define(:enable_endpoint, action: :enable)
      define(:rotate_endpoint_secret, action: :rotate_secret)
      define(:destroy_endpoint, action: :destroy)
    end

    resource Delivery do
      define(:list_deliveries, action: :recent)
      define(:get_delivery, action: :read, get_by: [:id])
    end

    resource(Lagrange.Webhooks.InboundReceipt)
  end

  @doc "Every event type an endpoint may subscribe to: the configured catalogues' union."
  @spec event_types() :: [String.t()]
  def event_types do
    :lagrange_kernel
    |> Lagrange.Config.get_env(__MODULE__, [])
    |> Keyword.get(:catalogues, [])
    |> Enum.flat_map(& &1.event_types())
    |> Enum.uniq()
  end

  @doc """
  Records one delivery of event `type` per enabled endpoint of `tenant_id`
  subscribed to it, in the caller's transaction.
  """
  @spec publish(Ash.UUID.t(), String.t(), map()) :: {:ok, [Delivery.t()]} | {:error, term()}
  def publish(tenant_id, type, data) when is_binary(tenant_id) and is_binary(type) do
    event_id = "msg_" <> Ash.UUIDv7.generate()

    payload = %{
      "type" => type,
      "timestamp" => DateTime.to_iso8601(DateTime.utc_now()),
      "data" => data
    }

    Endpoint
    |> Ash.Query.for_read(:subscribed, %{type: type}, tenant: tenant_id, authorize?: false)
    |> Ash.read()
    |> case do
      {:ok, []} ->
        {:ok, []}

      {:ok, endpoints} ->
        Ash.transact(Delivery, fn -> deliver(endpoints, event_id, type, payload) end)

      {:error, error} ->
        {:error, error}
    end
  end

  defp deliver(endpoints, event_id, type, payload) do
    Enum.reduce_while(endpoints, {:ok, []}, fn endpoint, {:ok, acc} ->
      %{endpoint_id: endpoint.id, event_id: event_id, type: type, payload: payload}
      |> then(&Ash.Changeset.for_create(Delivery, :publish, &1, tenant: endpoint.tenant_id))
      |> Ash.create(authorize?: false)
      |> case do
        {:ok, delivery} -> {:cont, {:ok, [delivery | acc]}}
        {:error, error} -> {:halt, {:error, error}}
      end
    end)
    |> case do
      {:ok, deliveries} -> Enum.reverse(deliveries)
      {:error, error} -> Ash.DataLayer.rollback(Delivery, error)
    end
  end

  @doc "Delivers `delivery`'s event to its endpoint again, under the same `webhook-id`."
  @spec replay_delivery(Delivery.t(), keyword()) :: {:ok, Delivery.t()} | {:error, term()}
  def replay_delivery(%Delivery{} = delivery, opts \\ []) do
    Delivery
    |> Ash.Changeset.for_create(:replay, %{delivery_id: delivery.id}, opts)
    |> Ash.create()
  end
end
