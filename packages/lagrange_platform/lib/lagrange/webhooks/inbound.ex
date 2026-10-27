defmodule Lagrange.Webhooks.Inbound do
  @moduledoc """
  An inbound webhook source and the one way its events are received
  (`webhooks/FR-004`): verified, stored once per key, and handled by an
  effect after the commit. The product declares its sources and their
  verifiers (`platform/FR-035`); `config :lagrange_platform, Lagrange.Webhooks.Inbound,
  sources: %{key => [module:, secret:]}` adds secrets and further sources,
  and its keys win over the declaration's.
  """
  @moduledoc tier: :extension

  alias Lagrange.Webhooks.InboundReceipt

  @callback verify(raw_body :: binary(), headers :: [{String.t(), String.t()}], secret :: term()) ::
              :ok | {:error, term()}
  @callback normalize(payload :: map()) :: map()
  @callback idempotency_key(payload :: map()) :: String.t()
  @callback handle(event :: map()) :: :ok | {:error, term()}
  @doc "Whether the source takes deliveries now; a source that does not is 404."
  @callback available?() :: boolean()
  @optional_callbacks available?: 0

  @doc "The configured module of `source`, or `nil`."
  @spec source(String.t()) :: module() | nil
  def source(source) do
    case config(source) do
      nil -> nil
      opts -> Keyword.fetch!(opts, :module)
    end
  end

  @spec receive(String.t(), binary(), [{String.t(), String.t()}]) ::
          {:ok, :accepted | :duplicate}
          | {:error, :not_found | :unauthorized | :unverified | term()}
  def receive(source, raw_body, headers) when is_binary(source) and is_binary(raw_body) do
    with {:ok, module, secret} <- lookup(source),
         :ok <- verify(module, raw_body, headers, secret),
         {:ok, payload} <- decode(raw_body) do
      record(source, module.idempotency_key(payload), payload)
    end
  end

  defp lookup(source) do
    case config(source) do
      nil -> {:error, :not_found}
      opts -> available(Keyword.fetch!(opts, :module), opts)
    end
  end

  defp available(module, opts) do
    Code.ensure_loaded(module)

    if function_exported?(module, :available?, 0) and not module.available?(),
      do: {:error, :not_found},
      else: {:ok, module, secret(opts)}
  end

  defp secret(opts) do
    case Keyword.get(opts, :secret) do
      fun when is_function(fun, 0) -> fun.()
      secret -> secret
    end
  end

  defp verify(module, raw_body, headers, secret) do
    case module.verify(raw_body, headers, secret) do
      :ok -> :ok
      {:error, :unauthorized} -> {:error, :unauthorized}
      {:error, _reason} -> {:error, :unverified}
    end
  end

  defp decode(raw_body) do
    case Jason.decode(raw_body) do
      {:ok, %{} = payload} -> {:ok, payload}
      _other -> {:error, :unverified}
    end
  end

  defp record(source, key, payload) do
    InboundReceipt
    |> Ash.Changeset.for_create(:receive, %{source: source, key: key, payload: payload})
    |> Ash.create(authorize?: false, return_skipped_upsert?: true)
    |> case do
      {:ok, receipt} ->
        if receipt.__metadata__[:upsert_skipped], do: {:ok, :duplicate}, else: {:ok, :accepted}

      {:error, error} ->
        {:error, error}
    end
  end

  defp config(source) do
    configured =
      :lagrange_platform
      |> Lagrange.Config.get_env(__MODULE__, [])
      |> Keyword.get(:sources, %{})
      |> Map.get(source)

    case Map.get(Lagrange.Product.Declaration.sources(), source) do
      nil -> configured
      declared -> Keyword.merge(declared, configured || [])
    end
  end
end
