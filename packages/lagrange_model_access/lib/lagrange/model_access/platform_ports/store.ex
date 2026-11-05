defmodule Lagrange.Platform.Ports.Store do
  @moduledoc "`Lagrange.Engine.Store` over `Lagrange.Storage.Objects` (`engine/FR-442`)."
  @moduledoc tier: :public

  use Boundary, top_level?: true, check: [in: false, out: false]
  @behaviour Lagrange.Engine.Store

  alias Lagrange.Storage.Objects

  @impl true
  defdelegate put(key, body, content_type, opts), to: Objects

  @impl true
  defdelegate get(key, opts), to: Objects

  @impl true
  defdelegate put_stream(key, source, content_type, opts), to: Objects

  @impl true
  defdelegate stream_to(key, into, opts), to: Objects

  @impl true
  def head(key, opts) do
    with {:ok, head} <- Objects.head(key, opts),
         do: {:ok, Map.take(head, [:byte_size, :content_type])}
  end

  @impl true
  defdelegate artifact_key(artifact), to: Objects

  @impl true
  defdelegate transcript_key(tenant_id, run_id, tool_use_id), to: Objects

  @impl true
  defdelegate run_archive_key(tenant_id, run_id), to: Objects
end
