defmodule Lagrange.Engine.Store.LiveConformanceTest do
  @moduledoc """
  `Lagrange.Platform.Ports.Store` against the store conformance suite
  (`verification/FR-037`). No test tier provides S3, so the adapter's
  `transport:` seam is answered by an in-memory bucket that speaks the
  status codes `Lagrange.Storage.Objects` reads; everything above the wire runs.
  """
  use ExUnit.Case, async: true

  use Lagrange.Ports.Conformance,
    port: :store,
    adapter: Lagrange.Platform.Ports.Store,
    tier: :every_push

  use Lagrange.Engine.Store.Conformance,
    adapter: Lagrange.Platform.Ports.Store,
    opts: :bucket

  def bucket do
    {:ok, bucket} = Agent.start_link(fn -> %{} end)
    [transport: &answer(bucket, &1)]
  end

  defp answer(bucket, %{method: :put, key: key, body: body, headers: headers}) do
    type = headers |> Map.new() |> Map.get("content-type")
    Agent.update(bucket, &Map.put(&1, key, {body, type}))
    {:ok, %{status: 200, body: "", headers: %{}}}
  end

  defp answer(bucket, %{method: :get, key: key} = request) do
    case Agent.get(bucket, &Map.get(&1, key)) do
      {body, type} ->
        body = if request.into, do: Enum.into([body], request.into), else: body
        {:ok, %{status: 200, body: body, headers: %{"content-type" => [type]}}}

      nil ->
        {:ok, %{status: 404, body: "", headers: %{}}}
    end
  end

  defp answer(bucket, %{method: :head, key: key}) do
    case Agent.get(bucket, &Map.get(&1, key)) do
      {body, type} ->
        headers = %{"content-type" => [type], "content-length" => ["#{byte_size(body)}"]}
        {:ok, %{status: 200, body: "", headers: headers}}

      nil ->
        {:ok, %{status: 404, body: "", headers: %{}}}
    end
  end
end
