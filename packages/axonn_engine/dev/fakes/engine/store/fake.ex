defmodule Axonn.Engine.Store.Fake do
  @moduledoc """
  `Axonn.Engine.Store` in memory, for tests and a credential-less dev
  (`agents/FR-442`). Blobs live in a public ETS table for the node's life.
  """
  @behaviour Axonn.Engine.Store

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
