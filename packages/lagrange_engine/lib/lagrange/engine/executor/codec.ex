defmodule Lagrange.Engine.Executor.Codec do
  @moduledoc """
  How an executor's reply becomes a recording's lines and back
  (`agents/FR-420`). A reply that is not worth serving encodes to `:skip`
  and its call stays unrecorded.
  """
  @moduledoc tier: :internal

  @callback encode(result :: term()) :: {:ok, [String.t()]} | :skip
  @callback decode(lines :: [String.t()]) :: term()
end
