defmodule Axonn.Engine.Store do
  @moduledoc """
  The engine's blob store (`agents/FR-442`): artifacts, tool transcripts and
  run archives, each under a key the platform derives from what it holds.
  `config :axonn_engine, Axonn.Engine, store:` names the implementation.
  """

  @type blob :: %{body: binary(), content_type: String.t() | nil}

  @callback put(
              key :: String.t(),
              body :: binary(),
              content_type :: String.t(),
              opts :: keyword()
            ) ::
              :ok | {:error, term()}
  @callback get(key :: String.t(), opts :: keyword()) :: {:ok, blob()} | {:error, term()}
  @callback artifact_key(%{tenant_id: term(), id: term()}) :: String.t()
  @callback transcript_key(tenant_id :: term(), run_id :: term(), tool_use_id :: term()) ::
              {:ok, String.t()} | {:error, term()}
  @callback run_archive_key(tenant_id :: term(), run_id :: term()) ::
              {:ok, String.t()} | {:error, term()}

  @doc "Keeps `body` under `key`."
  def put(key, body, content_type, opts \\ []), do: call(:put, [key, body, content_type, opts])

  @doc "The blob under `key`; `{:error, :object_not_found}` when there is none."
  def get(key, opts \\ []), do: call(:get, [key, opts])

  def artifact_key(artifact), do: call(:artifact_key, [artifact])

  def transcript_key(tenant_id, run_id, tool_use_id),
    do: call(:transcript_key, [tenant_id, run_id, tool_use_id])

  def run_archive_key(tenant_id, run_id), do: call(:run_archive_key, [tenant_id, run_id])

  defp call(callback, args), do: Axonn.Engine.Binding.call(:store, callback, args)
end
