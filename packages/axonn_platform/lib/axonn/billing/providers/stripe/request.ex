defmodule Axonn.Billing.Providers.Stripe.Request do
  @moduledoc """
  The one request the platform makes to Stripe, for its own billing and for a
  person's connected account (`billing/FR-002`, `sandbox/FR-244`,
  `agents/FR-318`): one pinned `Stripe-Version`, bearer auth, through
  `Axonn.Http`, and one error shape.
  """

  @api_base "https://api.stripe.com"
  # The pinned API version is a name, not a date. lint.comments:allow
  @version "2025-08-27.basil"

  @type error :: {:stripe, non_neg_integer(), String.t() | non_neg_integer()} | Exception.t()

  @doc "The pinned API version."
  @spec version() :: String.t()
  def version, do: @version

  @doc """
  Calls Stripe. `opts`: `:base_url` (the API by default), `:form`, `:params`,
  `:idempotency_key`, and `:req_options`, the caller's test seam.
  """
  @spec request(atom(), String.t(), String.t() | nil, keyword()) ::
          {:ok, term()} | {:error, error()}
  def request(method, path, key, opts \\ []) do
    headers =
      [{"stripe-version", @version}] ++
        List.wrap(opts[:idempotency_key] && {"idempotency-key", opts[:idempotency_key]})

    [
      method: method,
      base_url: Keyword.get(opts, :base_url, @api_base),
      url: path,
      headers: headers,
      auth: {:bearer, key || ""}
    ]
    |> Keyword.merge(for {k, v} <- Keyword.take(opts, [:form, :params]), v != nil, do: {k, v})
    |> Keyword.merge(Keyword.get(opts, :req_options, []))
    |> then(&Axonn.Http.request(__MODULE__, &1))
    |> case do
      {:ok, %Req.Response{body: body}} ->
        {:ok, body}

      {:error, %{kind: :too_large, status: status}} ->
        {:error, {:stripe, status, "the answer was too large to read"}}

      {:error, %{status: nil, reason: exception}} ->
        {:error, exception}

      {:error, %{status: status, reason: body}} ->
        {:error, {:stripe, status, message(body, status)}}
    end
  end

  defp message(%{"error" => %{"message" => message}}, _status), do: message
  defp message(%{"error_description" => message}, _status), do: message
  defp message(%{"error" => error}, _status) when is_binary(error), do: error
  defp message(_body, status), do: "status #{status}"
end
