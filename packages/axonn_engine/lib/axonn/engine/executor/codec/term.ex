defmodule Axonn.Engine.Executor.Codec.Term do
  @moduledoc """
  A tool's reply as one line, the external term format in Base64
  (`agents/FR-420`).
  """
  @moduledoc tier: :internal
  @behaviour Axonn.Engine.Executor.Codec

  @impl true
  def encode(result), do: {:ok, [result |> :erlang.term_to_binary() |> Base.encode64()]}

  @impl true
  def decode([line]), do: :erlang.binary_to_term(Base.decode64!(line), [:safe])
end
