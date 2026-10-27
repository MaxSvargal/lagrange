defmodule Lagrange.Webhooks.Effects.DeliverWebhook do
  @moduledoc """
  One attempt at a delivery (`webhooks/FR-003`): re-resolves the endpoint's
  URL, posts the signed event to the approved address, and records the
  outcome on the delivery and the endpoint's run of failures.
  """
  @moduledoc tier: :internal
  @behaviour Lagrange.Resource.Effect

  alias Lagrange.Http
  alias Lagrange.Http.Destination
  alias Lagrange.Webhooks.Delivery
  alias Lagrange.Webhooks.Endpoint
  alias Lagrange.Webhooks.Signature

  @base_delay 5
  @cap 6 * 60 * 60
  @final_attempt 8
  @disable_after 15
  @response_cap 65_536

  @impl true
  def run(%{"id" => id}, _context) do
    with {:ok, delivery} <- Ash.get(Delivery, id, authorize?: false),
         {:ok, endpoint} <- Ash.get(Endpoint, delivery.endpoint_id, authorize?: false) do
      attempt(delivery, endpoint)
    end
  end

  @doc "The delay before attempt `n + 1`, after `n` failed: 5 s doubling, up to 20% jitter, capped at 6 h."
  @spec delay(pos_integer()) :: pos_integer()
  def delay(attempts) do
    base = min(@base_delay * Integer.pow(2, attempts - 1), @cap)
    min(base + :rand.uniform(max(div(base, 5), 1)), @cap)
  end

  defp attempt(%Delivery{status: status}, _endpoint) when status in [:delivered, :discarded],
    do: :ok

  defp attempt(delivery, %Endpoint{enabled: false}) do
    delivery
    |> Ash.Changeset.for_update(:discard, %{}, authorize?: false)
    |> Ash.update()
    |> then(fn _ -> :ok end)
  end

  defp attempt(delivery, endpoint) do
    now = DateTime.utc_now()

    case Destination.resolve(endpoint.url) do
      {:ok, destination} ->
        case post(destination, delivery, endpoint, now) do
          {:ok, code} when code in 200..299 -> succeed(delivery, endpoint, code, now)
          {:ok, code} -> fail(delivery, endpoint, now, code, "the endpoint answered #{code}")
          {:error, error} -> fail(delivery, endpoint, now, nil, Http.describe(error))
        end

      {:error, refusal} ->
        fail(delivery, endpoint, now, nil, Destination.describe(refusal))
    end
  end

  defp post(destination, delivery, endpoint, now) do
    body = Jason.encode!(delivery.payload)
    timestamp = DateTime.to_unix(now)

    headers =
      Signature.headers(Endpoint.signing_secrets(endpoint), delivery.event_id, timestamp, body)

    %URI{} = uri = destination.uri
    url = %URI{uri | host: address(destination.address), port: destination.port}

    [
      url: URI.to_string(url),
      method: :post,
      body: body,
      headers: [{"content-type", "application/json"}, {"host", destination.host} | headers],
      redirect: false,
      receive_timeout: 10_000,
      decode_body: false,
      connect_options: [
        timeout: 5_000,
        hostname: destination.host,
        transport_opts: [server_name_indication: String.to_charlist(destination.host)]
      ]
    ]
    |> Keyword.merge(Keyword.get(config(), :req_options, []))
    |> then(&Http.request(:webhook, &1, cap: @response_cap))
    |> case do
      {:ok, %{status: status}} -> {:ok, status}
      {:error, %{status: status}} when is_integer(status) -> {:ok, status}
      {:error, error} -> {:error, error}
    end
  end

  defp succeed(delivery, endpoint, code, now) do
    with {:ok, _delivery} <-
           record(delivery, %{
             status: :delivered,
             attempts: delivery.attempts + 1,
             response_code: code,
             last_error: nil,
             last_attempt_at: now,
             next_attempt_at: nil
           }),
         {:ok, _endpoint} <- update(endpoint, :succeeded) do
      :ok
    end
  end

  defp fail(delivery, endpoint, now, code, error) do
    attempts = delivery.attempts + 1

    {status, next} =
      if attempts >= @final_attempt,
        do: {:failed, nil},
        else: {:pending, DateTime.add(now, delay(attempts))}

    with {:ok, _delivery} <-
           record(delivery, %{
             status: status,
             attempts: attempts,
             response_code: code,
             last_error: error,
             last_attempt_at: now,
             next_attempt_at: next
           }),
         {:ok, endpoint} <- update(endpoint, :failed),
         {:ok, _endpoint} <- maybe_disable(endpoint) do
      {:error, error}
    end
  end

  defp maybe_disable(%Endpoint{enabled: true, failure_count: count} = endpoint) do
    if count >= disable_after(), do: update(endpoint, :disable), else: {:ok, endpoint}
  end

  defp maybe_disable(endpoint), do: {:ok, endpoint}

  defp record(delivery, attrs) do
    delivery
    |> Ash.Changeset.for_update(:attempted, attrs, authorize?: false)
    |> Ash.update()
  end

  defp update(endpoint, action) do
    endpoint
    |> Ash.Changeset.for_update(action, %{}, authorize?: false)
    |> Ash.update()
  end

  defp address({_, _, _, _} = v4), do: to_string(:inet.ntoa(v4))
  defp address(v6), do: "[#{:inet.ntoa(v6)}]"

  defp disable_after, do: Keyword.get(config(), :disable_after, @disable_after)

  defp config, do: Lagrange.Config.get_env(:lagrange_platform, Lagrange.Webhooks, [])
end
