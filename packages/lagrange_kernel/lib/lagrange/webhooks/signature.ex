defmodule Lagrange.Webhooks.Signature do
  @moduledoc """
  Standard Webhooks signing and verification (`webhooks/FR-001`): HMAC-SHA256
  over `id.timestamp.body`, keyed by the base64 part of a `whsec_` secret.
  """
  @moduledoc tier: :internal

  @tolerance 300

  @doc "A new endpoint secret: 24 random bytes, `whsec_` and base64."
  @spec generate() :: String.t()
  def generate, do: "whsec_" <> Base.encode64(:crypto.strong_rand_bytes(24))

  @spec sign(String.t(), String.t(), integer(), binary()) :: String.t()
  def sign(secret, id, timestamp, body) do
    "v1," <>
      Base.encode64(:crypto.mac(:hmac, :sha256, key(secret), "#{id}.#{timestamp}.#{body}"))
  end

  @doc "The three delivery headers for `body`, signed with each of `secrets`."
  @spec headers([String.t()], String.t(), integer(), binary()) :: [{String.t(), String.t()}]
  def headers(secrets, id, timestamp, body) do
    [
      {"webhook-id", id},
      {"webhook-timestamp", Integer.to_string(timestamp)},
      {"webhook-signature", Enum.map_join(secrets, " ", &sign(&1, id, timestamp, body))}
    ]
  end

  @spec verify(binary(), [{String.t(), String.t()}], String.t(), keyword()) ::
          :ok
          | {:error,
             :missing_headers | :invalid_timestamp | :timestamp_out_of_range | :signature_mismatch}
  def verify(body, headers, secret, opts \\ []) do
    now = Keyword.get_lazy(opts, :now, fn -> System.os_time(:second) end)

    with {:ok, id, stamp, given} <- read(headers),
         {:ok, timestamp} <- timestamp(stamp),
         :ok <- fresh(timestamp, now) do
      expected = sign(secret, id, timestamp, body)

      if given
         |> String.split(" ", trim: true)
         |> Enum.any?(&Plug.Crypto.secure_compare(&1, expected)),
         do: :ok,
         else: {:error, :signature_mismatch}
    end
  end

  defp read(headers) do
    with {_, id} <- List.keyfind(headers, "webhook-id", 0),
         {_, stamp} <- List.keyfind(headers, "webhook-timestamp", 0),
         {_, given} <- List.keyfind(headers, "webhook-signature", 0) do
      {:ok, id, stamp, given}
    else
      nil -> {:error, :missing_headers}
    end
  end

  defp timestamp(stamp) do
    case Integer.parse(stamp) do
      {timestamp, ""} -> {:ok, timestamp}
      _other -> {:error, :invalid_timestamp}
    end
  end

  defp fresh(timestamp, now) when abs(now - timestamp) <= @tolerance, do: :ok
  defp fresh(_timestamp, _now), do: {:error, :timestamp_out_of_range}

  defp key("whsec_" <> encoded), do: Base.decode64!(encoded)
  defp key(secret), do: Base.decode64!(secret)
end
