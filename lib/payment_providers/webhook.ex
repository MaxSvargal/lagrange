defmodule PaymentProviders.Webhook do
  @moduledoc """
  Verifies a Stripe webhook request: the `Stripe-Signature` header's `v1`
  HMAC-SHA256 of `"<t>.<raw body>"` under the endpoint's signing secret,
  compared in constant time, with `t` no older than five minutes, as Stripe
  documents. The body must be the bytes Stripe sent; `PaymentProviders.BodyReader`
  keeps them.
  """

  @tolerance 300

  @type error :: :no_secret | :no_signature | :bad_signature | :too_old | :bad_payload

  @doc """
  The event in `payload` when `header` signs it under `secret`.
  `opts[:now]` is the current Unix time; `opts[:tolerance]` the age in
  seconds a signature may have.
  """
  @spec verify(binary(), String.t() | nil, String.t() | nil, keyword()) ::
          {:ok, map()} | {:error, error()}
  def verify(payload, header, secret, opts \\ [])

  def verify(_payload, _header, secret, _opts) when secret in [nil, ""],
    do: {:error, :no_secret}

  def verify(_payload, header, _secret, _opts) when header in [nil, ""],
    do: {:error, :no_signature}

  def verify(payload, header, secret, opts) when is_binary(payload) do
    now = Keyword.get_lazy(opts, :now, fn -> System.system_time(:second) end)
    tolerance = Keyword.get(opts, :tolerance, @tolerance)

    with {:ok, timestamp, signatures} <- parse(header),
         :ok <- signed?(payload, timestamp, signatures, secret),
         :ok <- fresh?(timestamp, now, tolerance) do
      decode(payload)
    end
  end

  @doc "The `Stripe-Signature` header Stripe would send for `payload` at `timestamp`."
  @spec sign(binary(), String.t(), integer()) :: String.t()
  def sign(payload, secret, timestamp \\ System.system_time(:second)),
    do: "t=#{timestamp},v1=#{digest(timestamp, payload, secret)}"

  defp parse(header) do
    pairs =
      for part <- String.split(header, ","),
          [key, value] <- [String.split(String.trim(part), "=", parts: 2)],
          do: {key, value}

    with {"t", t} <- List.keyfind(pairs, "t", 0),
         {timestamp, ""} <- Integer.parse(t),
         [_ | _] = signatures <- for({"v1", sig} <- pairs, do: sig) do
      {:ok, timestamp, signatures}
    else
      _malformed -> {:error, :no_signature}
    end
  end

  defp signed?(payload, timestamp, signatures, secret) do
    expected = digest(timestamp, payload, secret)

    if Enum.any?(signatures, &Plug.Crypto.secure_compare(&1, expected)),
      do: :ok,
      else: {:error, :bad_signature}
  end

  defp fresh?(timestamp, now, tolerance) do
    if timestamp < now - tolerance, do: {:error, :too_old}, else: :ok
  end

  defp decode(payload) do
    case Jason.decode(payload) do
      {:ok, %{} = event} -> {:ok, event}
      _not_an_event -> {:error, :bad_payload}
    end
  end

  defp digest(timestamp, payload, secret) do
    :hmac
    |> :crypto.mac(:sha256, secret, "#{timestamp}.#{payload}")
    |> Base.encode16(case: :lower)
  end
end
