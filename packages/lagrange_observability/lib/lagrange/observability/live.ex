defmodule Lagrange.Observability.Live do
  @moduledoc """
  The live topics of kept records (`observability/FR-021`): a source's
  batches on `"observe:source:<id>"` as `{:batch, source_id, seq}`, a
  subject kind's changes on `"observe:state:<kind>"` as
  `{:state, key, from, to}`.
  """
  @moduledoc tier: :internal

  @doc "The topic of `source_id`'s batches."
  @spec source_topic(String.t()) :: String.t()
  def source_topic(source_id), do: "observe:source:#{source_id}"

  @doc "The topic of the changes of subjects of `kind`."
  @spec state_topic(String.t()) :: String.t()
  def state_topic(kind), do: "observe:state:#{kind}"

  @doc "Subscribes the caller to `topic`."
  @spec subscribe(String.t()) :: :ok | {:error, term()}
  def subscribe(topic),
    do: Phoenix.PubSub.subscribe(Lagrange.Observability.Config.pubsub(), topic)

  @doc false
  @spec broadcast(String.t(), term()) :: :ok
  def broadcast(topic, message) do
    _ = Phoenix.PubSub.broadcast(Lagrange.Observability.Config.pubsub(), topic, message)
    :ok
  end
end
