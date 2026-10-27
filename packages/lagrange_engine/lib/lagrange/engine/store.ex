defmodule Lagrange.Engine.Store do
  @moduledoc """
  The engine's blob store (`engine/FR-442`): artifacts, tool transcripts and
  run archives, each under a key the platform derives from what it holds.
  `config :lagrange_engine, Lagrange.Engine, store:` names the implementation.
  """
  @moduledoc tier: :extension

  @type blob :: %{body: binary(), content_type: String.t() | nil}

  @callback put(
              key :: String.t(),
              body :: binary(),
              content_type :: String.t(),
              opts :: keyword()
            ) ::
              :ok | {:error, term()}
  @callback get(key :: String.t(), opts :: keyword()) :: {:ok, blob()} | {:error, term()}
  @callback put_stream(
              key :: String.t(),
              source :: Enumerable.t(),
              content_type :: String.t(),
              opts :: keyword()
            ) :: :ok | {:error, term()}
  @callback stream_to(key :: String.t(), into :: Collectable.t(), opts :: keyword()) ::
              {:ok, term()} | {:error, term()}
  @callback head(key :: String.t(), opts :: keyword()) ::
              {:ok, %{byte_size: non_neg_integer(), content_type: String.t() | nil}}
              | {:error, term()}
  @callback artifact_key(%{tenant_id: term(), id: term()}) :: String.t()
  @callback transcript_key(tenant_id :: term(), run_id :: term(), tool_use_id :: term()) ::
              {:ok, String.t()} | {:error, term()}
  @callback run_archive_key(tenant_id :: term(), run_id :: term()) ::
              {:ok, String.t()} | {:error, term()}

  @doc "Keeps `body` under `key`."
  def put(key, body, content_type, opts \\ []), do: call(:put, [key, body, content_type, opts])

  @doc "The blob under `key`; `{:error, :object_not_found}` when there is none."
  def get(key, opts \\ []), do: call(:get, [key, opts])

  @doc """
  Keeps an enumerable of binaries under `key` without holding it whole;
  `opts[:kind]` names the size ceiling it is held to.
  """
  def put_stream(key, source, content_type, opts \\ []),
    do: call(:put_stream, [key, source, content_type, opts])

  @doc "Streams the blob under `key` into `into` and answers the collected result."
  def stream_to(key, into, opts \\ []), do: call(:stream_to, [key, into, opts])

  @doc "The size and type of the blob under `key`, without its bytes."
  def head(key, opts \\ []), do: call(:head, [key, opts])

  def artifact_key(artifact), do: call(:artifact_key, [artifact])

  def transcript_key(tenant_id, run_id, tool_use_id),
    do: call(:transcript_key, [tenant_id, run_id, tool_use_id])

  def run_archive_key(tenant_id, run_id), do: call(:run_archive_key, [tenant_id, run_id])

  defp call(callback, args), do: Lagrange.Engine.Binding.call(:store, callback, args)
end
