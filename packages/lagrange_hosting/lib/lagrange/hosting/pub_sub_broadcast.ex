defmodule Lagrange.Hosting.PubSubBroadcast do
  @moduledoc """
  The `module` of a resource's `pub_sub`, broadcasting on the PubSub
  `Lagrange.Platform.Config.pubsub/0` names at the time of the broadcast.
  """

  @doc false
  @spec broadcast(String.t(), String.t(), term()) :: :ok | {:error, term()}
  def broadcast(topic, _event, payload),
    do: Phoenix.PubSub.broadcast(Lagrange.Platform.Config.pubsub(), topic, payload)
end
