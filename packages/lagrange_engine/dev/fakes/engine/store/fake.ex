defmodule Lagrange.Engine.Store.Fake do
  @moduledoc """
  `Lagrange.Engine.Store` in memory, for tests and a credential-less dev
  (`engine/FR-442`). Blobs live in a public ETS table for the node's life.
  """
  @behaviour Lagrange.Engine.Store

  @table __MODULE__

  @impl true
  def put(key, body, content_type, _opts) when is_binary(key) and is_binary(body) do
    :ets.insert(table(), {key, %{body: body, content_type: content_type}})
    :ok
  end

  @impl true
  def get(key, _opts) when is_binary(key) do
    case :ets.lookup(table(), key) do
      [{^key, blob}] -> {:ok, blob}
      [] -> {:error, :object_not_found}
    end
  end

  @impl true
  def put_stream(key, source, content_type, opts) when is_binary(key) do
    body = Enum.into(source, <<>>)

    case Keyword.get(opts, :max_bytes) do
      limit when is_integer(limit) and byte_size(body) > limit ->
        {:error, {:object_too_large, limit}}

      _limit ->
        put(key, body, content_type, opts)
    end
  end

  @impl true
  def stream_to(key, into, opts) when is_binary(key) do
    with {:ok, %{body: body}} <- get(key, opts) do
      {:ok, Enum.into([slice(body, Keyword.get(opts, :range))], into)}
    end
  end

  @impl true
  def head(key, opts) when is_binary(key) do
    with {:ok, %{body: body, content_type: type}} <- get(key, opts),
         do: {:ok, %{byte_size: byte_size(body), content_type: type}}
  end

  defp slice(body, nil), do: body

  defp slice(body, first..last//1) do
    from = min(first, byte_size(body))
    binary_part(body, from, min(last + 1, byte_size(body)) - from)
  end

  @doc "Drops the blob under `key`."
  def delete(key) when is_binary(key) do
    :ets.delete(table(), key)
    :ok
  end

  @impl true
  def artifact_key(%{tenant_id: tenant_id, id: id}), do: "tenants/#{tenant_id}/artifacts/#{id}"

  @impl true
  def transcript_key(tenant_id, run_id, tool_use_id),
    do: {:ok, "tenants/#{tenant_id}/runs/#{run_id}/tool_results/#{tool_use_id}"}

  @impl true
  def run_archive_key(tenant_id, run_id),
    do: {:ok, "tenants/#{tenant_id}/runs/#{run_id}/archive.jsonl.gz"}

  defp table do
    case :ets.whereis(@table) do
      :undefined ->
        try do
          :ets.new(@table, [:named_table, :public, :set, {:heir, heir(), nil}])
        rescue
          ArgumentError -> @table
        end

      _tid ->
        @table
    end
  end

  defp heir, do: Process.whereis(:init)
end
