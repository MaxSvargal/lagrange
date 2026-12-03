defmodule Lagrange.Platform.Serving do
  use Boundary, top_level?: true, check: [in: false, out: false]

  @moduledoc """
  Whether this node takes new traffic (`deployment/FR-070`). It serves from
  boot until a drain starts; the edge's health check reads it through
  `/_lagrange/serving` on every endpoint.
  """

  @key {__MODULE__, :draining}

  @spec serving?() :: boolean()
  def serving?, do: not :persistent_term.get(@key, false)

  @doc "Stops taking new traffic, for the rest of the node's life."
  @spec stop() :: :ok
  def stop, do: :persistent_term.put(@key, true)

  @doc false
  @spec reset() :: :ok
  def reset do
    _ = :persistent_term.erase(@key)
    :ok
  end
end
